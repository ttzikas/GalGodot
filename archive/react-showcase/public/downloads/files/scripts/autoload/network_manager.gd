extends Node
## Autoload NetworkManager — UI-facing facade over the verified LAN transport.
##
## UI scenes (table_session.gd, main_menu.gd) call THIS API; every call delegates to
## networking/net_session.gd (autoload NetSession: WebSocketMultiplayerPeer, handshake
## quarantine, HELLO_JOIN/WELCOME peer tokens, seq + RESYNC, projection firewall,
## server-side pause/ownership validation). NetworkManager adds:
##   - relay of NetSession signals (roll toasts, state, chronicle) to UI scenes
##   - GameState mirroring (role, room code, pause, combat) so scenes stay in sync
##   - the envelope/projection builders (LanProjection) used by tests and Phase 3 maps

signal snapshot_received(payload: Dictionary)
signal roll_toast_received(toast: Dictionary)
signal audio_cue_received(cue_id: String, volume_db: float)
signal intent_received_by_gm(peer_id: int, envelope: Dictionary)
signal state_changed()
signal chronicle_updated()

const RoomCodeScript = preload("res://networking/room_code.gd")
const DEFAULT_PORT := 7777
var seq_counter: int = 0
var connected_peers: Dictionary = {} # peer_id -> { "seat_id": String, "role": String }


func _ready() -> void:
    var ns = _ns()
    if ns == null:
        return
    ns.roll_toast.connect(func(t: Dictionary) -> void: roll_toast_received.emit(t))
    ns.lobby_changed.connect(func(_s: Array, _i: Dictionary) -> void: _sync_game_state())
    ns.session_state_changed.connect(func(_t: String, _e: bool) -> void: _sync_game_state())
    ns.room_closed.connect(func(_m: String) -> void: _sync_game_state())
    ns.chronicle_changed.connect(func(_e: Array) -> void: chronicle_updated.emit())


func _ns():
    return get_node_or_null("/root/NetSession")


func _sync_game_state() -> void:
    var ns = _ns()
    if ns == null:
        return
    var target := GameState.Role.NONE
    match str(ns.role):
        "gm":
            target = GameState.Role.GM
        "player":
            target = GameState.Role.PLAYER
    if GameState.role != target:
        GameState.set_role(target)
    GameState.room_code = str(ns.display_codes()) if target != GameState.Role.NONE else ""
    GameState.set_paused(bool(ns.paused) if target != GameState.Role.NONE else false)
    if target == GameState.Role.GM:
        var meta: Dictionary = ns.campaign_state.get("session_meta", {}) if ns.campaign_state.get("session_meta", {}) is Dictionary else {}
        GameState.combat_mode = bool(meta.get("combat_mode", false))
    elif target == GameState.Role.PLAYER:
        var sess: Dictionary = ns.player_snapshot.get("session", {}) if ns.player_snapshot.get("session", {}) is Dictionary else {}
        GameState.combat_mode = bool(sess.get("combat_mode", false))
    else:
        GameState.combat_mode = false
    state_changed.emit()


# ---------------------------------------------------------------------------
# Room lifecycle (delegates to NetSession)
# ---------------------------------------------------------------------------

func generate_room_code() -> String:
    var rng := RandomNumberGenerator.new()
    rng.randomize()
    return RoomCodeScript.generate_short_code(rng)


func host_room(port: int = DEFAULT_PORT) -> String:
    var ns = _ns()
    if ns == null:
        return ""
    var profile: Dictionary = {}
    var ss = get_node_or_null("/root/SaveStore")
    if ss != null:
        profile = ss.load_profile()
    seq_counter = 0
    var err: int = ns.host_room(str(profile.get("gm_name", "Game Master")), str(profile.get("room_name_default", "TableChronicle Room")), port)
    _sync_game_state()
    return str(ns.short_code) if err == OK else ""


## `code` may be the short table code (CRYP-74) or the 8-char routing code; a non-empty
## host_ip forces manual IP:port routing (same-PC tests / routers that block beacons).
func join_room(code: String, host_ip: String = "", port: int = DEFAULT_PORT) -> void:
    var ns = _ns()
    if ns == null:
        return
    var profile: Dictionary = {}
    var ss = get_node_or_null("/root/SaveStore")
    if ss != null:
        profile = ss.load_profile()
    var manual := ""
    if host_ip.strip_edges() != "":
        manual = "%s:%d" % [host_ip.strip_edges(), port]
    ns.join_room(code.strip_edges(), str(profile.get("display_name", "Player")), manual)
    _sync_game_state()


func leave() -> void:
    var ns = _ns()
    if ns != null:
        ns.leave_room(true)
    _sync_game_state()


func is_in_room() -> bool:
    var ns = _ns()
    return ns != null and bool(ns.is_connected_to_room)


func gm_campaign() -> Dictionary:
    var ns = _ns()
    return ns.campaign_state if ns != null else {}


func player_snapshot() -> Dictionary:
    var ns = _ns()
    return ns.player_snapshot if ns != null else {}


func chronicle_for_viewer() -> Array:
    var ns = _ns()
    return ns.chronicle_for_viewer() if ns != null else []


# ---------------------------------------------------------------------------
# GM operations (authoritative, validated + broadcast by NetSession)
# ---------------------------------------------------------------------------

func gm_set_paused(flag: bool) -> void:
    var ns = _ns()
    if ns != null:
        ns.set_paused(flag)


func gm_set_combat(flag: bool) -> void:
    var ns = _ns()
    if ns != null:
        ns.set_combat_mode(flag)


func gm_public_roll(label: String, expr: String) -> void:
    var ns = _ns()
    if ns != null:
        ns.gm_public_roll(label, expr)


## Hidden GM roll: full result stays in the gm_only chronicle; players only receive
## NetSession.make_hidden_roll_toast() — "DM rolled", total null, no breakdown.
func gm_hidden_roll(label: String, expr: String) -> void:
    var ns = _ns()
    if ns != null:
        ns.gm_hidden_roll(label, expr)


func post_chronicle(channel: String, audience: String, text: String) -> void:
    var ns = _ns()
    if ns != null:
        ns.gm_post_chronicle(channel, audience, text)


# ---------------------------------------------------------------------------
# Player operations (intents only — the GM validates, rolls and mutates)
# ---------------------------------------------------------------------------

func player_roll(expr: String, label: String = "") -> void:
    var ns = _ns()
    if ns != null:
        ns.player_roll_intent(expr, label)


func player_talk(text: String) -> void:
    var ns = _ns()
    if ns != null:
        ns.player_table_talk(text)


# ---------------------------------------------------------------------------
# Envelope / projection builders (kept for tests and Phase 3 map snapshots)
# ---------------------------------------------------------------------------

func broadcast_player_snapshot(campaign: Dictionary) -> Dictionary:
    assert(GameState.is_gm(), "Only the GM may project player snapshots.")
    var projected := LanProjection.project_snapshot_for_players(campaign)
    return _wrap_envelope("STATE_SNAPSHOT_PLAYER", "players", projected)


func broadcast_roll_toast(roll_data: Dictionary, hidden_from_players: bool) -> Dictionary:
    assert(GameState.is_gm(), "Only the GM may broadcast roll toasts.")
    var projected := LanProjection.project_roll_toast(roll_data, hidden_from_players)
    return _wrap_envelope("ROLL_TOAST", "players", projected)


func send_player_intent(intent_type: String, payload: Dictionary) -> Dictionary:
    return _wrap_envelope(intent_type, "gm", payload)


func _wrap_envelope(msg_type: String, audience: String, payload: Dictionary) -> Dictionary:
    seq_counter += 1
    return {
        "msg_id": "msg_%d_%d" % [int(Time.get_unix_time_from_system()), seq_counter],
        "seq": seq_counter,
        "type": msg_type,
        "audience": audience,
        "timestamp_ms": Time.get_ticks_msec(),
        "payload": payload
    }
