extends Node
## Autoload NetSession (NodePath /root/NetSession on ALL peers — required for RPC checksums).
##
## LAN Sync Protocol v2 (GM-vs-Player filtered, envelope-based):
##   Envelope: {msg_id, seq, type, audience, timestamp_ms, payload} (net_message.schema.json)
##   Player -> GM: HELLO_JOIN, SET_READY, INTENT_MOVE, INTENT_COMBAT_ACTION,
##                 INTENT_LOOT_ACTION, INTENT_ROLL, TABLE_TALK, RESYNC_REQUEST
##   GM -> Players: STATE_SNAPSHOT_PLAYER, ENTITY_UPSERT, ENTITY_REMOVE, MAP_SWITCH,
##                  COMBAT_SYNC, AUDIO_CUE, ROLL_TOAST, CHRONICLE_APPEND (+ WELCOME / JOIN_REJECTED)
##
## Core security rule: the GM NEVER serializes CampaignState wholesale. Every outbound
## player packet is built fresh by PacketPolicy.project_for_player(campaign_state, peer_id, role)
## (allowlist construction) and re-checked by assert_clean_for_player(). Hidden entities are
## omitted (ENTITY_REMOVE on hide), creatures expose hp_band only, preloaded_maps / seeds /
## gm_only / undo stack / peer tokens of others never leave GM RAM. Players send intents;
## the GM validates paused/combat/ownership before mutating authoritative state.
##
## Transport: WebSocketMultiplayerPeer (ws:// LAN TCP) — Android/desktop can host,
## HTML5 browsers join (browser sandbox blocks listening sockets; host_room() refuses there).

signal session_state_changed(status_text: String, is_error: bool)
signal lobby_changed(seats: Array, info: Dictionary)
signal chronicle_changed(entries_public: Array)
signal roll_toast(toast: Dictionary)
signal room_closed(message: String)
signal audit_logged(line: String)
signal nearby_rooms_changed(rooms: Array)

const RoomCode = preload("res://networking/room_code.gd")
const PacketPolicy = preload("res://networking/packet_policy.gd")
const BeaconScript = preload("res://networking/lan_beacon.gd")

const PROTOCOL_VERSION: int = 2
const DEFAULT_PORT: int = 7777
const MAX_PLAYERS: int = 8
const HANDSHAKE_TIMEOUT_MS: int = 10000
const JOIN_TIMEOUT_SEC: float = 14.0
const PLAYER_MSG_TYPES: Array[String] = [
    "HELLO_JOIN", "SET_READY", "INTENT_MOVE", "INTENT_COMBAT_ACTION",
    "INTENT_LOOT_ACTION", "INTENT_ROLL", "TABLE_TALK", "RESYNC_REQUEST"
]
const VALID_DICE_SIDES: Array[int] = [4, 6, 8, 10, 12, 20, 100]

var role: String = "none" # "none" | "gm" | "player"
var is_connected_to_room: bool = false
var room_code: String = ""   # 8-char IPv4 routing code (browser join path)
var short_code: String = ""  # CRYP-74 style table code (beacon / QR / manual)
var room_name: String = ""
var room_ip: String = ""
var bind_port: int = DEFAULT_PORT
var candidate_codes: Array = []
var pending_intent: String = "join"
var paused: bool = false

var campaign_state: Dictionary = {} # GM authoritative state (RAM + GM disk only)
var player_snapshot: Dictionary = {} # player: ONLY projected data ever received
var my_peer_token: String = "" # player-side session token (in-memory, never persisted)
var my_seat_id: String = ""
var audit_lines: Array = []
var nearby_rooms: Array = []

var _ws: WebSocketMultiplayerPeer = null
var _peers: Dictionary = {}        # authenticated: peer_id -> seat Dictionary
var _pending_peers: Dictionary = {} # quarantined sockets: peer_id -> deadline_ms
var _pending_join: Dictionary = {}
var _attempt_id: int = 0
var _beacon: Node = null
var _beacon_seen: Dictionary = {}
var _seq: int = 0
var _peer_tokens: Dictionary = {}  # GM-side: peer_id -> token (in-memory only)
var _seat_by_token: Dictionary = {} # token -> seat_id (reconnect lookup)
var _last_rx_seq: int = 0
var _resync_requested: bool = false
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
    process_mode = Node.PROCESS_MODE_ALWAYS
    _rng.randomize()
    multiplayer.peer_connected.connect(_on_peer_connected)
    multiplayer.peer_disconnected.connect(_on_peer_disconnected)
    multiplayer.connected_to_server.connect(_on_connected_to_server)
    multiplayer.connection_failed.connect(_on_connection_failed)
    multiplayer.server_disconnected.connect(_on_server_disconnected)


func _process(_delta: float) -> void:
    if role == "gm" and _ws != null and _pending_peers.size() > 0:
        var now := Time.get_ticks_msec()
        var expired: Array = []
        for id in _pending_peers.keys():
            if now > int(_pending_peers[id]):
                expired.append(id)
        for id in expired:
            _pending_peers.erase(id)
            _close_remote_socket(int(id))
            _log_audit("Closed socket %s: no valid HELLO_JOIN within 10s (0 state packets were sent)." % str(id))


# ---------------------------------------------------------------------------
# Room lifecycle
# ---------------------------------------------------------------------------

func host_room(gm_name: String, chosen_room_name: String, port: int = DEFAULT_PORT) -> Error:
    if OS.has_feature("web"):
        var msg := "Browsers cannot host socket servers (HTML5 sandbox blocks listening ports). Host from the Android APK or a desktop build, then join from this browser using Join a Room."
        session_state_changed.emit(msg, true)
        room_closed.emit(msg)
        return ERR_UNAVAILABLE

    leave_room(true)
    _attempt_id += 1
    var clean_gm := _clean_text(gm_name, 32, "Game Master")
    room_name = _clean_text(chosen_room_name, 48, "TableChronicle Room")

    var ws := WebSocketMultiplayerPeer.new()
    ws.inbound_buffer_size = 262144
    ws.outbound_buffer_size = 262144
    var err := ws.create_server(port, "*")
    if err != OK:
        var fail_msg := "Could not listen on LAN port %d (error %d). Close any other room on this port and retry." % [port, err]
        session_state_changed.emit(fail_msg, true)
        room_closed.emit(fail_msg)
        return err

    _ws = ws
    multiplayer.multiplayer_peer = _ws
    role = "gm"
    bind_port = port
    is_connected_to_room = true
    paused = false
    _seq = 0
    _refresh_candidates(port)
    room_code = str(candidate_codes[0]["code"]) if candidate_codes.size() > 0 else ""
    room_ip = str(candidate_codes[0]["ip"]) if candidate_codes.size() > 0 else ""
    short_code = RoomCode.generate_short_code(_rng)

    _build_campaign_fixture(clean_gm)
    _log_audit("GM hosting port %d. Short code %s · routing code %s. CampaignState stays in GM RAM (preloaded_maps, gm_only, gm_undo_stack)." % [port, short_code, room_code])
    session_state_changed.emit("Hosting LAN room %s on port %d — share the codes." % [short_code, port], false)
    _emit_local_lobby()
    _save_campaign_backup()
    _start_beacon(true)
    return OK


func join_room(code_text: String, player_name: String, manual_address: String = "") -> Error:
    leave_room(true)
    _attempt_id += 1
    var target_ip := ""
    var target_port := DEFAULT_PORT
    var trimmed := code_text.strip_edges()
    var short_in := RoomCode.normalize_short_code(trimmed)
    var routing_in := RoomCode.format_input(trimmed)
    var using_short := RoomCode.is_valid_short_code(short_in)
    var manual := manual_address.strip_edges() != ""

    if manual:
        var parsed := RoomCode.parse_manual_address(manual_address)
        if not bool(parsed["ok"]):
            session_state_changed.emit(str(parsed["error"]), true)
            room_closed.emit(str(parsed["error"]))
            return ERR_INVALID_PARAMETER
        target_ip = str(parsed["ip"])
        target_port = int(parsed["port"])
    elif using_short:
        var found := false
        for r in nearby_rooms:
            if r is Dictionary and str(r.get("short_code", "")) == short_in:
                target_ip = str(r.get("ip", ""))
                target_port = int(r.get("port", DEFAULT_PORT))
                found = true
                break
        if not found:
            var m := "Short code %s not heard yet. Short codes resolve via the LAN beacon on Android/desktop apps — in a browser, use the GM's 8-character join code (%s on their screen) or manual IP:port." % [short_in, "XXXX-XXXX"]
            session_state_changed.emit(m, true)
            room_closed.emit(m)
            return ERR_INVALID_PARAMETER
    else:
        var parsed := RoomCode.decode(trimmed)
        if not bool(parsed["ok"]):
            session_state_changed.emit(str(parsed["error"]), true)
            room_closed.emit(str(parsed["error"]))
            return ERR_INVALID_PARAMETER
        target_ip = str(parsed["ip"])
        target_port = int(parsed["port"])

    var ws := WebSocketMultiplayerPeer.new()
    ws.inbound_buffer_size = 262144
    ws.outbound_buffer_size = 262144
    ws.handshake_timeout = 10.0
    var url := "ws://%s:%d" % [target_ip, target_port]
    var err := ws.create_client(url)
    if err != OK:
        var fail_msg := "Could not start LAN connection to %s (error %d)." % [url, err]
        session_state_changed.emit(fail_msg, true)
        room_closed.emit(fail_msg)
        return err

    _ws = ws
    _pending_join = {
        "short_code": short_in if using_short else "",
        "routing_code": routing_in if not using_short else "",
        "display_name": _clean_text(player_name, 32, "Player"),
        "manual_join": manual,
        "target_url": url
    }
    multiplayer.multiplayer_peer = _ws
    role = "player"
    is_connected_to_room = false
    player_snapshot.clear()
    my_seat_id = ""
    _last_rx_seq = 0
    _resync_requested = false
    _log_audit("Connecting to %s ..." % url)
    session_state_changed.emit("Connecting to %s on local Wi-Fi/hotspot…" % url, false)

    var this_attempt := _attempt_id
    get_tree().create_timer(JOIN_TIMEOUT_SEC).timeout.connect(func():
        if this_attempt == _attempt_id and role == "player" and not is_connected_to_room:
            _fail_and_reset("Join timed out reaching %s. Same Wi-Fi/hotspot as the GM? (AP client isolation blocks some guest networks.)" % url)
    )
    return OK


func set_my_ready(ready_flag: bool) -> void:
    if role == "player" and is_connected_to_room and _ws != null:
        _c2s_envelope.rpc_id(1, _make_client_envelope("SET_READY", {"ready": bool(ready_flag)}))


func player_roll_intent(expr: String, label: String = "") -> void:
    if role == "player" and is_connected_to_room and _ws != null:
        _c2s_envelope.rpc_id(1, _make_client_envelope("INTENT_ROLL", {"expr": expr, "label": label}))


func player_table_talk(text: String) -> void:
    if role == "player" and is_connected_to_room and _ws != null:
        _c2s_envelope.rpc_id(1, _make_client_envelope("TABLE_TALK", {"text": text}))


func player_move_intent(path: Array) -> void:
    if role == "player" and is_connected_to_room and _ws != null:
        _c2s_envelope.rpc_id(1, _make_client_envelope("INTENT_MOVE", {"entity_id": my_seat_id, "path": path}))


func gm_public_roll(label: String, expr: String) -> void:
    if role != "gm":
        return
    var parsed := _parse_roll_expr(expr)
    if parsed.is_empty():
        _log_audit("GM roll rejected: bad expression '%s'." % expr)
        return
    var result := _roll_dice(parsed)
    var author := str(campaign_state.get("session_meta", {}).get("title", "GM"))
    var gm_name := ""
    var seats: Array = campaign_state.get("seats", [])
    if seats.size() > 0:
        gm_name = str((seats[0] as Dictionary).get("player_name", "GM"))
    var entry := _append_chronicle("rolls", "all", {
        "author": gm_name, "label": label, "expr": expr,
        "rolls": result["rolls"], "total": result["total"]
    })
    var toast := {
        "kind": "public",
        "display": "%s rolled %s%s" % [gm_name, expr, (" — " + label) if label != "" else ""],
        "expr_public": expr,
        "rolls_shown": result["rolls"],
        "total": result["total"],
        "breakdown": null,
        "author_label": gm_name,
        "outcome_label": null
    }
    _broadcast_players("ROLL_TOAST", toast)
    _broadcast_players("CHRONICLE_APPEND", {"entry": _public_entry_shape(entry)})
    roll_toast.emit(toast)
    _log_audit("GM public roll %s = %s (audience all, seq %d)." % [expr, str(result["total"]), _seq])


func gm_hidden_roll(label: String, expr: String) -> void:
    if role != "gm":
        return
    var parsed := _parse_roll_expr(expr)
    if parsed.is_empty():
        return
    var result := _roll_dice(parsed)
    # Full details logged to audience gm_only ONLY — never transmitted.
    var _entry := _append_chronicle("rolls", "gm_only", {
        "author": "GM", "label": label, "expr": expr,
        "rolls": result["rolls"], "total": result["total"], "target_value": null
    })
    # Players receive a toast with NO die values (single source of truth, unit-tested).
    var toast := make_hidden_roll_toast()
    _broadcast_players("ROLL_TOAST", toast)
    roll_toast.emit({"kind": "gm_hidden_local", "display": "GM hidden roll: %s = %s (%s)" % [expr, str(result["total"]), label], "total": result["total"]})
    _log_audit("GM HIDDEN roll %s = %s (%s). Players got ROLL_TOAST{kind:gm_hidden,total:null}. Full values in gm_only chronicle." % [expr, str(result["total"]), label])
    _save_campaign_backup()


func set_paused(pause_flag: bool) -> void:
    if role != "gm":
        return
    paused = pause_flag
    (campaign_state["rules"] as Dictionary)["paused"] = pause_flag
    (campaign_state["session_meta"] as Dictionary)["status"] = "paused" if pause_flag else "active"
    _broadcast_players("COMBAT_SYNC", _combat_sync_payload())
    _log_audit("GM set paused=%s — server now %s mutation intents." % [str(pause_flag), "rejects" if pause_flag else "accepts"])
    _emit_local_lobby()
    _save_campaign_backup()


## The ONLY payload players ever receive for a hidden GM roll: no die values, no expression.
static func make_hidden_roll_toast() -> Dictionary:
    return {
        "kind": "gm_hidden",
        "display": "DM rolled",
        "expr_public": null,
        "rolls_shown": null,
        "total": null,
        "breakdown": null,
        "author_label": "GM",
        "outcome_label": null
    }


## GM narration / system lines. audience "all" is broadcast as CHRONICLE_APPEND;
## audience "gm_only" is stored on the GM and never transmitted.
func gm_post_chronicle(channel: String, audience: String, text: String) -> void:
    if role != "gm" or campaign_state.is_empty():
        return
    var entry := _append_chronicle(channel, audience, {"author": "GM", "text": text})
    if audience == "all":
        _broadcast_players("CHRONICLE_APPEND", {"entry": _public_entry_shape(entry)})
    _save_campaign_backup()
    _emit_local_lobby()


func set_combat_mode(flag: bool) -> void:
    if role != "gm" or campaign_state.is_empty():
        return
    var meta: Dictionary = campaign_state["session_meta"]
    meta["combat_mode"] = flag
    meta["round_number"] = 1 if flag else 0
    meta["turn_index"] = 0
    _broadcast_players("COMBAT_SYNC", _combat_sync_payload())
    gm_post_chronicle("combat", "all", "Combat has begun!" if flag else "Combat has ended.")
    _log_audit("GM set combat_mode=%s -> COMBAT_SYNC broadcast." % str(flag))


## Chronicle as the viewer is allowed to see it: GM = everything (with audience tags),
## player = ONLY the audience-"all" entries the GM sent.
func chronicle_for_viewer() -> Array:
    if role == "gm":
        return (campaign_state.get("chronicle_entries", []) as Array).duplicate(true)
    var list = player_snapshot.get("chronicle_public", [])
    return (list as Array).duplicate(true) if list is Array else []


func display_codes() -> String:
    if role == "gm":
        return "%s · join %s" % [short_code, room_code]
    var sc := str(_pending_join.get("short_code", ""))
    var rc := str(_pending_join.get("routing_code", ""))
    return sc if sc != "" else rc


func leave_room(silent: bool = false) -> void:
    var had_session := role != "none" or _ws != null
    _attempt_id += 1
    _reset_transport()
    role = "none"
    is_connected_to_room = false
    room_code = ""
    short_code = ""
    room_ip = ""
    room_name = ""
    campaign_state.clear()
    player_snapshot.clear()
    my_peer_token = ""
    my_seat_id = ""
    candidate_codes = []
    paused = false
    if not silent and had_session:
        room_closed.emit("Left room.")


func _reset_transport() -> void:
    if _beacon != null:
        _beacon.stop()
        _beacon.queue_free()
        _beacon = null
    _beacon_seen.clear()
    nearby_rooms.clear()
    _peers.clear()
    _pending_peers.clear()
    _pending_join.clear()
    _peer_tokens.clear()
    _seat_by_token.clear()
    if multiplayer.multiplayer_peer != null:
        multiplayer.multiplayer_peer.close()
        multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
    if _ws != null:
        _ws.close()
        _ws = null


func _fail_and_reset(message: String) -> void:
    _reset_transport()
    role = "none"
    is_connected_to_room = false
    campaign_state.clear()
    player_snapshot.clear()
    session_state_changed.emit(message, true)
    room_closed.emit(message)


# ---------------------------------------------------------------------------
# CampaignState fixture (Phase 1 PoC — inert secrecy fixtures, NOT gameplay)
# ---------------------------------------------------------------------------

func _build_campaign_fixture(clean_gm: String) -> void:
    var gm_seat := {
        "seat_id": "gm_host", "peer_id": 1, "player_name": clean_gm,
        "character_id": null, "figurine_entity_id": null,
        "connected": true, "ready": true, "peer_token_hash": null
    }
    campaign_state = {
        "schema_version": "1.0.0",
        "campaign_id": "camp_phase1_fx",
        "session_meta": {
            "campaign_id": "camp_phase1_fx",
            "title": "Table at the Sunken Gatehouse",
            "status": "active",
            "active_map_id": "map_dungeon_proto_01",
            "round_number": 0,
            "turn_index": 0,
            "combat_mode": false,
            "audio_state": {"ambience_id": "amb_dungeon_deep", "master_volume": 0.8, "muted": false}
        },
        "preloaded_maps": [
            _fixture_map("gm_slot_1", "Outer Halls", "Goblin ambush — false shrine (UNREVEALED)", 90211),
            _fixture_map("gm_slot_2", "Flooded Ossuary", "Drowning crypt twist (UNREVEALED)", 90212),
            _fixture_map("gm_slot_3", "Warden's Vault", "Mimic treasure hall (UNREVEALED)", 90213)
        ],
        "seats": [gm_seat],
        "entities": [
            {
                "entity_id": "ent_door_1", "kind": "door", "public_name": "Oak Door",
                "gm_name": null, "visibility": "visible", "size_squares": 1,
                "pos": {"x": 5.0, "y": 11.0}, "conditions": [], "hp": {"current": 15, "max": 15},
                "seat_owner_id": null, "character_id": null, "mini_texture": "maps/dungeon/prop_door_iron_wood.png",
                "gm_only": {"notes": "", "secret_hp_override": null, "assigned_loot_ids": [], "stat_block_overrides": {}},
                "inventory": []
            },
            {
                "entity_id": "ent_goblin_1", "kind": "creature", "public_name": "Hooded Figure",
                "gm_name": "Goblin ambusher (HIDDEN)", "visibility": "hidden", "size_squares": 1,
                "pos": {"x": 14.0, "y": 6.0}, "conditions": [], "hp": {"current": 7, "max": 7},
                "seat_owner_id": null, "character_id": null, "mini_texture": "tokens/mini_goblin_raider.png",
                "gm_only": {"notes": "Surprise round from rubble", "secret_hp_override": null, "assigned_loot_ids": ["loot_signet_ring"], "stat_block_overrides": {}},
                "inventory": []
            },
            {
                "entity_id": "ent_chest_1", "kind": "loot_pile", "public_name": "Ironbound Chest",
                "gm_name": null, "visibility": "visible", "size_squares": 1,
                "pos": {"x": 10.0, "y": 4.0}, "conditions": [], "hp": {"current": 1, "max": 1},
                "seat_owner_id": null, "character_id": null, "mini_texture": null,
                "gm_only": {"notes": "Poisoned signet ring inside (unrevealed)", "secret_hp_override": null, "assigned_loot_ids": ["loot_signet_ring"], "stat_block_overrides": {}},
                "inventory": [{"public_label": "Something glints inside"}]
            }
        ],
        "chronicle_entries": [
            {
                "id": "chr_story_1", "timestamp": _now_iso(), "channel": "story", "audience": "all",
                "payload": {"author": "GM", "text": "Session start: the party descends into the stone gatehouse."},
                "undo_ref_id": null
            },
            {
                "id": "chr_gm_1", "timestamp": _now_iso(), "channel": "story", "audience": "gm_only",
                "payload": {"text": "Secret: the west brazier is a lever for the false wall."},
                "undo_ref_id": null
            }
        ],
        "gm_undo_stack": [],
        "rules": {"ruleset": "dnd_5e_2024", "homebrew_allowed": false, "paused": false},
        "dm_notes_global": "GM fixture: hidden lever behind west brazier; mimic in vault hall."
    }


func _fixture_map(map_id: String, public_title: String, gm_title: String, seed_value: int) -> Dictionary:
    return {
        "map_id": map_id, "schema_version": "1.0.0", "scenario_template_id": "dungeon",
        "public_title": public_title, "gm_title": gm_title,
        "level_range": {"min": 1, "max": 3},
        "hook_public": "Smoke rises from the ruined gatehouse at dusk.",
        "dm_hook_notes": "Ambush prepared behind pillars.",
        "ambience": {"ambience_id": "amb_dungeon_deep", "volume": 0.7},
        "lighting": {"ambient_darkness": 0.85, "ambient_tint_hex": "#1b2030", "firelight_glow": true},
        "grid": {
            "width_squares": 24, "height_squares": 18, "cell_size_ft": 5,
            "fog_mode": "fog_of_war", "lights": [], "render_scale_px_per_square": 256
        },
        "generator": {
            "algorithm_id": "rooms_corridors_loops_v1", "procedural_seed": seed_value,
            "room_count_target": 6, "branch_factor": 2.0, "loop_chance": 0.35, "dead_end_ratio": 0.2
        },
        "terrain_layers": [],
        "dm_notes": "", "updated_at": _now_iso()
    }


# ---------------------------------------------------------------------------
# MultiplayerAPI transport callbacks
# ---------------------------------------------------------------------------

func _on_peer_connected(id: int) -> void:
    if role == "gm" and multiplayer.is_server() and id != 1:
        _pending_peers[id] = Time.get_ticks_msec() + HANDSHAKE_TIMEOUT_MS
        _log_audit("Socket peer %d connected -> QUARANTINED (0 state packets until HELLO_JOIN verified)." % id)


func _on_peer_disconnected(id: int) -> void:
    _pending_peers.erase(id)
    if role == "gm" and multiplayer.is_server() and _peers.has(id):
        var seat: Dictionary = _peers[id]
        seat["connected"] = false
        # Seat preserved (peer_token allows reconnect this session); broadcast updated snapshot.
        _log_audit("Peer %d (%s) disconnected — seat kept for token reconnect; snapshot updated." % [id, str(seat.get("player_name", ""))])
        _broadcast_snapshot_to_players()
        _emit_local_lobby()
    elif role == "player" and id == 1:
        _fail_and_reset("Disconnected from GM's room.")


func _on_connected_to_server() -> void:
    if role != "player" or _ws == null:
        return
    var hello := {
        "protocol": PROTOCOL_VERSION,
        "room_code": str(_pending_join.get("short_code", "")),
        "routing_code": str(_pending_join.get("routing_code", "")),
        "player_name": str(_pending_join.get("display_name", "Player")),
        "character_id": null,
        "create_new": true,
        "peer_token": my_peer_token, # reconnect token if we have one this session
        "client_platform": OS.get_name(),
        "manual_join": bool(_pending_join.get("manual_join", false))
    }
    _log_audit("Socket open -> sending HELLO_JOIN (codes, name, protocol only).")
    _c2s_envelope.rpc_id(1, _make_client_envelope("HELLO_JOIN", hello))
    session_state_changed.emit("Connected to GM socket — verifying room code…", false)


func _on_connection_failed() -> void:
    if role == "player" and not is_connected_to_room:
        _fail_and_reset("Could not connect to GM. Same Wi-Fi/hotspot? Room open on GM? If this page is https://, serve it over http:// on LAN so ws:// is allowed.")


func _on_server_disconnected() -> void:
    if role == "player":
        _fail_and_reset("The GM closed the room (or left the Wi-Fi).")


# ---------------------------------------------------------------------------
# Envelope RPCs — identical on host & clients (same script/NodePath)
# ---------------------------------------------------------------------------

@rpc("any_peer", "call_remote", "reliable", 0)
func _c2s_envelope(env: Dictionary) -> void:
    if role != "gm" or not multiplayer.is_server():
        return
    var sender_id := multiplayer.get_remote_sender_id()
    if sender_id <= 1:
        return
    if not _valid_envelope_shape(env):
        _log_audit("Rejected malformed envelope from peer %d." % sender_id)
        return
    var t := str(env.get("type", ""))
    if t not in PLAYER_MSG_TYPES:
        _log_audit("Rejected unknown player message type '%s' from peer %d." % [t, sender_id])
        return
    var payload: Dictionary = env.get("payload", {}) if env.get("payload", {}) is Dictionary else {}

    if t == "HELLO_JOIN":
        _handle_hello_join(sender_id, payload)
        return
    if not _peers.has(sender_id):
        _log_audit("Peer %d sent %s before HELLO_JOIN — ignored (quarantine)." % [sender_id, t])
        return
    if bool((campaign_state["rules"] as Dictionary).get("paused", false)) and t != "TABLE_TALK" and t != "RESYNC_REQUEST":
        _log_audit("Ignored %s from peer %d while room is paused (server-side pause check)." % [t, sender_id])
        return

    match t:
        "SET_READY":
            _handle_set_ready(sender_id, bool(payload.get("ready", false)))
        "INTENT_MOVE", "INTENT_COMBAT_ACTION", "INTENT_LOOT_ACTION":
            _handle_validated_intent(sender_id, t, payload)
        "INTENT_ROLL":
            _handle_player_roll(sender_id, payload)
        "TABLE_TALK":
            _handle_table_talk(sender_id, payload)
        "RESYNC_REQUEST":
            _log_audit("RESYNC_REQUEST from peer %d (their last_seq=%s) — sending fresh projection." % [sender_id, str(payload.get("last_seq", "?"))])
            _send_snapshot_to(sender_id)


@rpc("authority", "call_remote", "reliable", 0)
func _s2c_envelope(env: Dictionary) -> void:
    if role != "player" or multiplayer.is_server():
        return
    if not _valid_envelope_shape(env):
        return
    var t := str(env.get("type", ""))
    var seq := int(env.get("seq", 0))
    if seq > _last_rx_seq + 1 and _last_rx_seq > 0:
        _log_audit("seq gap detected (had %d, got %d) — requesting RESYNC." % [_last_rx_seq, seq])
        if not _resync_requested:
            _resync_requested = true
            _c2s_envelope.rpc_id(1, _make_client_envelope("RESYNC_REQUEST", {"last_seq": _last_rx_seq}))
    _last_rx_seq = maxi(_last_rx_seq, seq)
    var payload: Dictionary = env.get("payload", {}) if env.get("payload", {}) is Dictionary else {}

    match t:
        "WELCOME":
            my_peer_token = str(payload.get("peer_token", ""))
            my_seat_id = str(payload.get("seat_id", ""))
            _log_audit("WELCOME received — session peer_token stored in RAM only (never persisted). seat=%s" % my_seat_id)
        "JOIN_REJECTED":
            _fail_and_reset(str(payload.get("reason", "Join rejected.")))
        "STATE_SNAPSHOT_PLAYER":
            if not PacketPolicy.assert_clean_for_player(payload):
                _fail_and_reset("Security guard blocked an unexpected packet field. Disconnected safely.")
                return
            player_snapshot = payload.duplicate(true)
            is_connected_to_room = true
            paused = bool((payload.get("session", {}) as Dictionary).get("paused", false))
            _resync_requested = false
            _log_audit("STATE_SNAPSHOT_PLAYER applied (seq %d). Forbidden GM keys on device: 0." % seq)
            var ss = get_node_or_null("/root/SaveStore")
            if ss != null and _pending_join.size() > 0:
                ss.remember_room(
                    str((payload.get("session", {}) as Dictionary).get("title", "TableChronicle Room")),
                    str(_pending_join.get("short_code", "")),
                    str(_pending_join.get("routing_code", "")),
                    "player"
                )
            session_state_changed.emit("Joined the table!", false)
            var seats: Array = player_snapshot.get("seats", []) if player_snapshot.get("seats", []) is Array else []
            lobby_changed.emit(seats, {"snapshot": player_snapshot})
            chronicle_changed.emit(_public_chronicle())
        "ENTITY_UPSERT", "ENTITY_REMOVE":
            _apply_entity_delta(t, payload)
        "MAP_SWITCH":
            player_snapshot = (payload.get("snapshot", player_snapshot) as Dictionary).duplicate(true)
            _log_audit("MAP_SWITCH to token %s (public_title: %s). Preloaded map ids never revealed." % [str(payload.get("map_instance_token", "")), str(payload.get("public_title", ""))])
            lobby_changed.emit(_snapshot_seats(), {"snapshot": player_snapshot})
        "COMBAT_SYNC":
            var sess: Dictionary = player_snapshot.get("session", {}) if player_snapshot.get("session", {}) is Dictionary else {}
            sess["combat_mode"] = bool(payload.get("combat_mode", false))
            sess["round_number"] = int(payload.get("round_number", 0))
            sess["turn_index"] = int(payload.get("turn_index", 0))
            sess["paused"] = bool(payload.get("paused", false))
            paused = bool(payload.get("paused", false))
            player_snapshot["session"] = sess
            _log_audit("COMBAT_SYNC — paused=%s combat_mode=%s round=%d." % [str(sess["paused"]), str(sess["combat_mode"]), int(sess["round_number"])])
            lobby_changed.emit(_snapshot_seats(), {"snapshot": player_snapshot})
        "AUDIO_CUE":
            var ap := str(payload.get("asset_path", ""))
            _log_audit("AUDIO_CUE %s (plays via AudioStreamPlayer only if ResourceLoader.exists() — real .ogg, never synthesized)." % ap)
        "ROLL_TOAST":
            roll_toast.emit(payload)
            _log_audit("ROLL_TOAST kind=%s display='%s' total=%s." % [str(payload.get("kind", "")), str(payload.get("display", "")), str(payload.get("total"))])
        "CHRONICLE_APPEND":
            var entry: Dictionary = payload.get("entry", {}) if payload.get("entry", {}) is Dictionary else {}
            if str(entry.get("audience", "")) == "all":
                var list: Array = player_snapshot.get("chronicle_public", []) if player_snapshot.get("chronicle_public", []) is Array else []
                list.append(entry)
                if list.size() > 200:
                    list = list.slice(list.size() - 200)
                player_snapshot["chronicle_public"] = list
                chronicle_changed.emit(_public_chronicle())


func _apply_entity_delta(t: String, payload: Dictionary) -> void:
    var list: Array = player_snapshot.get("entities", []) if player_snapshot.get("entities", []) is Array else []
    var ent: Dictionary = payload.get("entity", {}) if payload.get("entity", {}) is Dictionary else {}
    var eid := str(ent.get("entity_id", payload.get("entity_id", "")))
    if t == "ENTITY_REMOVE":
        var kept: Array = []
        for e in list:
            if e is Dictionary and str(e.get("entity_id", "")) != eid:
                kept.append(e)
        player_snapshot["entities"] = kept
        _log_audit("ENTITY_REMOVE %s (hidden from players)." % eid)
    else:
        var replaced := false
        for i in range(list.size()):
            if list[i] is Dictionary and str((list[i] as Dictionary).get("entity_id", "")) == eid:
                list[i] = ent
                replaced = true
        if not replaced:
            list.append(ent)
        player_snapshot["entities"] = list
        _log_audit("ENTITY_UPSERT %s (%s)." % [eid, str(ent.get("name", ""))])
    lobby_changed.emit(_snapshot_seats(), {"snapshot": player_snapshot})


# ---------------------------------------------------------------------------
# GM-side intent handlers (validation before mutation)
# ---------------------------------------------------------------------------

func _handle_hello_join(sender_id: int, p: Dictionary) -> void:
    var reject_reason := ""
    if int(p.get("protocol", -1)) != PROTOCOL_VERSION:
        reject_reason = "Version mismatch: GM runs protocol %d. Update your client." % PROTOCOL_VERSION
    elif not _codes_accepted(p):
        reject_reason = "Room code does not match this room (short code or 8-char join code)."
    elif not _peers.has(sender_id) and _peers.size() >= MAX_PLAYERS:
        reject_reason = "Room is full (%d players max in Phase 1 PoC)." % MAX_PLAYERS

    if reject_reason != "":
        _log_audit("Rejected HELLO_JOIN from peer %d BEFORE sending any state (%s)." % [sender_id, reject_reason])
        _send_to_peer(sender_id, "JOIN_REJECTED", {"reason": reject_reason})
        get_tree().create_timer(0.35).timeout.connect(func(): _close_remote_socket(sender_id))
        return

    # Reconnect via session peer_token (in-memory only)?
    var offered_token := str(p.get("peer_token", ""))
    if offered_token != "" and _seat_by_token.has(offered_token):
        var seat_id := str(_seat_by_token[offered_token])
        for seat in (campaign_state["seats"] as Array):
            if seat is Dictionary and str(seat.get("seat_id", "")) == seat_id:
                _peers.erase(int(seat.get("peer_id", 0)))
                seat["peer_id"] = sender_id
                seat["connected"] = true
                _peers[sender_id] = seat
                _pending_peers.erase(sender_id)
                _log_audit("Peer %d REATTACHED to seat %s via session peer_token." % [sender_id, seat_id])
                _send_to_peer(sender_id, "WELCOME", {"peer_token": offered_token, "seat_id": seat_id})
                _send_snapshot_to(sender_id)
                _broadcast_snapshot_to_others(sender_id)
                _emit_local_lobby()
                return

    var token := _rand_hex(16)
    var seat := {
        "seat_id": "seat_%d" % sender_id,
        "peer_id": sender_id,
        "player_name": _clean_text(str(p.get("player_name", "Player")), 32, "Player"),
        "character_id": p.get("character_id"),
        "figurine_entity_id": "ent_fig_seat_%d" % sender_id,
        "connected": true,
        "ready": false,
        "peer_token_hash": _sha256(token)
    }
    _peers[sender_id] = seat
    _peer_tokens[sender_id] = token
    _seat_by_token[token] = seat["seat_id"]
    (campaign_state["seats"] as Array).append(seat)
    _pending_peers.erase(sender_id)

    _log_audit("Verified peer %d. WELCOME (peer_token, single audience) + STATE_SNAPSHOT_PLAYER via rpc_id only." % sender_id)
    _send_to_peer(sender_id, "WELCOME", {"peer_token": token, "seat_id": str(seat["seat_id"])})
    _send_snapshot_to(sender_id)
    var entry := _append_chronicle("story", "all", {"author": "table", "text": "%s joined the table." % str(seat["player_name"])})
    _broadcast_players("CHRONICLE_APPEND", {"entry": _public_entry_shape(entry)})
    _broadcast_snapshot_to_others(sender_id)
    _emit_local_lobby()
    _save_campaign_backup()


func _codes_accepted(p: Dictionary) -> bool:
    var sc := str(p.get("room_code", ""))
    var rc := str(p.get("routing_code", ""))
    if sc != "" and sc == short_code:
        return true
    if rc != "":
        if rc == room_code:
            return true
        for cand in candidate_codes:
            if str(cand.get("code", "")) == rc:
                return true
    # SECURITY: a client-supplied "manual_join" flag must NEVER bypass the code
    # check. Manual IP:port is only a routing hint; a matching short code or
    # 8-char join code is still required (gap review: wrong-code device joined by IP).
    return false


func _handle_set_ready(sender_id: int, ready_flag: bool) -> void:
    var seat: Dictionary = _peers[sender_id]
    seat["ready"] = ready_flag
    _log_audit("SET_READY peer %d -> %s (identity from transport sender, not payload)." % [sender_id, str(ready_flag)])
    _broadcast_snapshot_to_players()
    _emit_local_lobby()
    _save_campaign_backup()


func _handle_validated_intent(sender_id: int, t: String, payload: Dictionary) -> void:
    var seat: Dictionary = _peers[sender_id]
    var meta: Dictionary = campaign_state["session_meta"]
    # Phase 1 validation plumbing (full rule checks arrive with gameplay phases):
    # - paused already rejected above; combat_mode/turn/ownership hooks here.
    if t == "INTENT_MOVE":
        var wants_own_figurine := str(payload.get("entity_id", "")) == str(seat.get("figurine_entity_id", "")) or str(payload.get("entity_id", "")) == str(seat.get("seat_id", ""))
        if not wants_own_figurine:
            _log_audit("Rejected %s from peer %d: entity is not their figurine (ownership check)." % [t, sender_id])
            return
        var path_len := (payload.get("path", []) as Array).size()
        _log_audit("INTENT_MOVE accepted from %s: %d squares requested (speed/difficult-terrain validation wired in Phase 3)." % [str(seat.get("player_name", "")), path_len])
    elif t == "INTENT_COMBAT_ACTION":
        if not bool(meta.get("combat_mode", false)):
            _log_audit("Rejected INTENT_COMBAT_ACTION from peer %d: combat_mode is off." % sender_id)
            return
        _log_audit("INTENT_COMBAT_ACTION accepted from %s: %s (action/bonus/reaction economy enforced in Phase 3)." % [str(seat.get("player_name", "")), str(payload.get("action_kind", ""))])
    elif t == "INTENT_LOOT_ACTION":
        _log_audit("INTENT_LOOT_ACTION accepted from %s: %s %s (encumbrance/homebrew flags checked in Phase 3)." % [str(seat.get("player_name", "")), str(payload.get("action", "")), str(payload.get("item_instance_id", ""))])
    seat["last_intent"] = {"type": t, "at": _now_iso()}


func _handle_player_roll(sender_id: int, p: Dictionary) -> void:
    var seat: Dictionary = _peers[sender_id]
    var expr := str(p.get("expr", ""))
    var parsed := _parse_roll_expr(expr)
    if parsed.is_empty():
        _log_audit("Rejected INTENT_ROLL from peer %d: invalid expression '%s'." % [sender_id, expr])
        return
    var result := _roll_dice(parsed) # rolled on GM — players never self-report totals
    var author := str(seat.get("player_name", "Player"))
    var label := str(p.get("label", ""))
    var entry := _append_chronicle("rolls", "all", {
        "author": author, "label": label, "expr": expr,
        "rolls": result["rolls"], "total": result["total"]
    })
    var toast := {
        "kind": "public",
        "display": "%s rolled %s%s" % [author, expr, (" — " + label) if label != "" else ""],
        "expr_public": expr,
        "rolls_shown": result["rolls"],
        "total": result["total"],
        "breakdown": null,
        "author_label": author,
        "outcome_label": null
    }
    _broadcast_players("ROLL_TOAST", toast)
    _broadcast_players("CHRONICLE_APPEND", {"entry": _public_entry_shape(entry)})
    roll_toast.emit(toast)
    _log_audit("INTENT_ROLL from %s: %s = %s (server RNG, seq %d)." % [author, expr, str(result["total"]), _seq])


func _handle_table_talk(sender_id: int, p: Dictionary) -> void:
    var seat: Dictionary = _peers[sender_id]
    var text := _clean_text(str(p.get("text", "")), 1000, "")
    if text.is_empty():
        return
    var author := str(seat.get("player_name", "Player"))
    var entry := _append_chronicle("table_talk", "all", {"author": author, "text": text})
    _broadcast_players("CHRONICLE_APPEND", {"entry": _public_entry_shape(entry)})
    _log_audit("TABLE_TALK from %s (chronicle seq %d)." % [author, _seq])
    _emit_local_lobby()


# ---------------------------------------------------------------------------
# GM-side send helpers
# ---------------------------------------------------------------------------

func _send_to_peer(peer_id: int, type: String, payload: Dictionary, audience: String = "players") -> void:
    if audience == "gm_only":
        return # never transmitted
    var env := _make_envelope(type, audience, payload)
    if type != "WELCOME" and type != "JOIN_REJECTED":
        if not PacketPolicy.assert_clean_for_player(env):
            _log_audit("BLOCKED %s to peer %d by PacketPolicy guard!" % [type, peer_id])
            return
    _s2c_envelope.rpc_id(peer_id, env)


func _broadcast_players(type: String, payload: Dictionary) -> void:
    for id in _peers.keys():
        _send_to_peer(int(id), type, payload)


func _send_snapshot_to(peer_id: int) -> void:
    var proj := PacketPolicy.project_for_player(campaign_state, peer_id, "player")
    _send_to_peer(peer_id, "STATE_SNAPSHOT_PLAYER", proj)


func _broadcast_snapshot_to_players() -> void:
    for id in _peers.keys():
        _send_snapshot_to(int(id))


func _broadcast_snapshot_to_others(except_peer_id: int) -> void:
    for id in _peers.keys():
        if int(id) != except_peer_id:
            _send_snapshot_to(int(id))


func _emit_local_lobby() -> void:
    if role != "gm":
        return
    var proj := PacketPolicy.project_for_player(campaign_state, 1, "gm")
    var seats: Array = proj["seats"]
    lobby_changed.emit(seats, {"campaign": campaign_state, "short_code": short_code, "room_code": room_code})


func _save_campaign_backup() -> void:
    if role != "gm" or campaign_state.is_empty():
        return
    var ss = get_node_or_null("/root/SaveStore")
    if ss != null:
        ss.export_campaign_local(campaign_state, short_code)


func _append_chronicle(channel: String, audience: String, payload: Dictionary) -> Dictionary:
    var entry := {
        "id": "chr_%s" % _rand_hex(6),
        "timestamp": _now_iso(),
        "channel": channel,
        "audience": audience,
        "payload": payload.duplicate(true),
        "undo_ref_id": null
    }
    (campaign_state["chronicle_entries"] as Array).append(entry)
    var stack: Array = campaign_state["gm_undo_stack"]
    stack.append({"seq": _seq + 1, "inverse": {"op": "remove_entry", "entry_id": entry["id"]}})
    if stack.size() > 100:
        campaign_state["gm_undo_stack"] = stack.slice(stack.size() - 100)
    chronicle_changed.emit(_public_chronicle())
    return entry


func _combat_sync_payload() -> Dictionary:
    var meta: Dictionary = campaign_state["session_meta"]
    return {
        "combat_mode": bool(meta.get("combat_mode", false)),
        "round_number": int(meta.get("round_number", 0)),
        "turn_index": int(meta.get("turn_index", 0)),
        "paused": bool((campaign_state["rules"] as Dictionary).get("paused", false)),
        "initiative": []
    }


func _public_entry_shape(entry: Dictionary) -> Dictionary:
    return {
        "id": str(entry.get("id", "")),
        "timestamp": str(entry.get("timestamp", "")),
        "channel": str(entry.get("channel", "story")),
        "audience": "all",
        "payload": (entry.get("payload", {}) as Dictionary).duplicate(true)
    }


func _public_chronicle() -> Array:
    var out: Array = []
    if role == "gm":
        for entry in (campaign_state.get("chronicle_entries", []) as Array):
            if entry is Dictionary and str(entry.get("audience", "")) == "all":
                out.append(_public_entry_shape(entry))
    else:
        var list = player_snapshot.get("chronicle_public", [])
        if list is Array:
            out = list.duplicate()
    return out


func _snapshot_seats() -> Array:
    var seats = player_snapshot.get("seats", [])
    return seats.duplicate() if seats is Array else []


func _make_envelope(type: String, audience: String, payload: Dictionary) -> Dictionary:
    _seq += 1
    return {
        "msg_id": "msg_%s" % _rand_hex(4),
        "seq": _seq,
        "type": type,
        "audience": audience,
        "timestamp_ms": int(Time.get_unix_time_from_system() * 1000.0),
        "payload": payload
    }


func _make_client_envelope(type: String, payload: Dictionary) -> Dictionary:
    return {
        "msg_id": "msg_%s" % _rand_hex(4),
        "seq": 0, # GM stamps real seq on all outbound traffic
        "type": type,
        "audience": "single",
        "timestamp_ms": int(Time.get_unix_time_from_system() * 1000.0),
        "payload": payload
    }


func _valid_envelope_shape(env: Dictionary) -> bool:
    return env.has("msg_id") and env.has("seq") and env.has("type") \
        and env.has("audience") and env.has("timestamp_ms") and env.has("payload") \
        and typeof(env.get("payload")) == TYPE_DICTIONARY


# ---------------------------------------------------------------------------
# Dice (server RNG — authoritative)
# ---------------------------------------------------------------------------

func _parse_roll_expr(expr: String) -> Dictionary:
    var s := expr.strip_edges().to_lower().replace(" ", "")
    var d_pos := s.find("d")
    if d_pos < 0:
        return {}
    var count_str := s.substr(0, d_pos)
    var rest := s.substr(d_pos + 1)
    var sides_str := rest
    var mod := 0
    var sign_pos := rest.find("+")
    if sign_pos < 0:
        sign_pos = rest.find("-")
    if sign_pos >= 0:
        sides_str = rest.substr(0, sign_pos)
        var mod_str := rest.substr(sign_pos)
        if mod_str.length() < 2:
            return {}
        for i in range(1, mod_str.length()):
            var ch := mod_str.substr(i, 1)
            if ch < "0" or ch > "9":
                return {}
        mod = int(mod_str)
        if absi(mod) > 99:
            return {}
    if count_str.is_empty():
        count_str = "1"
    for i in range(count_str.length()):
        var ch := count_str.substr(i, 1)
        if ch < "0" or ch > "9":
            return {}
    if sides_str.is_empty():
        return {}
    for i in range(sides_str.length()):
        var ch := sides_str.substr(i, 1)
        if ch < "0" or ch > "9":
            return {}
    var count := int(count_str)
    var sides := int(sides_str)
    if count < 1 or count > 10 or sides not in VALID_DICE_SIDES:
        return {}
    return {"count": count, "sides": sides, "mod": mod}


func _roll_dice(parsed: Dictionary) -> Dictionary:
    var rolls: Array = []
    var total := int(parsed.get("mod", 0))
    for i in range(int(parsed.get("count", 1))):
        var r := _rng.randi_range(1, int(parsed.get("sides", 20)))
        rolls.append(r)
        total += r
    return {"rolls": rolls, "total": total}


# ---------------------------------------------------------------------------
# LAN discovery beacon (native only; browsers join via routing code)
# ---------------------------------------------------------------------------

func _start_beacon(hosting: bool) -> void:
    if OS.has_feature("web"):
        return
    _beacon = BeaconScript.new()
    _beacon.name = "LanBeacon"
    _beacon.room_heard.connect(_on_beacon_heard)
    add_child(_beacon)
    var info: Dictionary = {}
    if hosting:
        info = {
            "short_code": short_code,
            "room_code": room_code,
            "room_name": room_name,
            "port": bind_port,
            "gm_name": str((campaign_state["seats"][0] as Dictionary).get("player_name", "Game Master"))
        }
    _beacon.configure(true, info)


func ensure_join_beacon() -> void:
    if OS.has_feature("web") or role != "none":
        return
    if _beacon == null:
        _beacon = BeaconScript.new()
        _beacon.name = "LanBeacon"
        _beacon.room_heard.connect(_on_beacon_heard)
        add_child(_beacon)
        _beacon.configure(true, {})


func _on_beacon_heard(info: Dictionary) -> void:
    if role == "gm":
        return
    var key := "%s:%d" % [str(info.get("ip", "")), int(info.get("port", 0))]
    _beacon_seen[key] = info
    nearby_rooms.clear()
    for k in _beacon_seen.keys():
        nearby_rooms.append(_beacon_seen[k])
    nearby_rooms_changed.emit(nearby_rooms)


# ---------------------------------------------------------------------------
# Utilities
# ---------------------------------------------------------------------------

static func get_host_ipv4_candidates() -> Array[String]:
    var private_list: Array[String] = []
    var other_list: Array[String] = []
    for addr in IP.get_local_addresses():
        var s := str(addr)
        if s.contains(":") or s.begins_with("169.254.") or s.begins_with("127."):
            continue
        if s.begins_with("192.168.") or s.begins_with("10.") or s.begins_with("172."):
            if s not in private_list:
                private_list.append(s)
        else:
            if s not in other_list:
                other_list.append(s)
    var out: Array[String] = []
    out.append_array(private_list)
    out.append_array(other_list)
    if out.is_empty():
        out.append("127.0.0.1")
    return out


func _refresh_candidates(port: int) -> void:
    candidate_codes.clear()
    for ip in get_host_ipv4_candidates():
        var code := RoomCode.encode(ip, port)
        if code != "":
            candidate_codes.append({"ip": ip, "code": code})


func _close_remote_socket(peer_id: int) -> void:
    if _ws != null:
        var wp := _ws.get_peer(peer_id)
        if wp != null:
            wp.close(1000, "Room handshake closed")


func _clean_text(raw: String, max_len: int, fallback: String) -> String:
    var s := raw.strip_edges()
    var out := ""
    for i in range(s.length()):
        var ch := s.substr(i, 1)
        if ch.unicode_at(0) >= 32:
            out += ch
    out = out.strip_edges()
    if out.length() > max_len:
        out = out.substr(0, max_len)
    return out if not out.is_empty() else fallback


func _rand_hex(n_bytes: int) -> String:
    var hex_chars := "0123456789abcdef"
    var s := ""
    for i in range(n_bytes * 2):
        s += hex_chars.substr(_rng.randi_range(0, 15), 1)
    return s


func _sha256(text: String) -> String:
    var ctx := HashingContext.new()
    ctx.start(HashingContext.HASH_SHA256)
    ctx.update(text.to_utf8_buffer())
    return ctx.finish().hex_encode()


func _now_iso() -> String:
    return Time.get_datetime_string_from_system(true).replace(" ", "T") + "Z"


func _log_audit(line: String) -> void:
    audit_lines.append(line)
    if audit_lines.size() > 40:
        audit_lines.pop_front()
    audit_logged.emit(line)
