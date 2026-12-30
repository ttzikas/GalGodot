extends RefCounted
## Server-side projection & outbound secrecy firewall (Core Security Rule).
##
## RULE 1 — Allowlist, never denylist: player DTOs are CONSTRUCTED from explicit
## allowlisted fields by project_for_player() / project_entity_for_player() /
## project_seat_for_player(). Newly added GM fields are private by default.
## RULE 2 — Defense in depth: assert_clean_for_player() recursively rejects any
## forbidden key at ANY nesting depth before a packet is handed to RPC, and again
## on the receiving player device.
## RULE 3 — Identity & validation live on the GM: intents carry no authority.

const FORBIDDEN_PLAYER_KEYS: Array[String] = [
    "dm_notes", "gm_notes", "private_notes", "secret_notes", "dm_notes_global",
    "hidden_creatures", "hidden_entities", "hidden_loot", "unrevealed_loot",
    "secret_rolls", "private_rolls", "gm_private_chronicle", "secret_chronicle",
    "preloaded_maps", "unused_maps", "preloaded_map_ids", "preloaded_map_slots",
    "procedural_seed", "generator_seed", "map_seed", "private_room_seed", "generator",
    "unexplored_tiles", "all_tiles", "private_world", "room_private",
    "undisclosed_properties", "curse_secret", "dm_only",
    # v2 protocol additions:
    "gm_only", "gm_name", "gm_title", "gm_undo_stack", "peer_token", "peer_tokens",
    "peer_token_hash", "peer_token_hashes", "stat_block_overrides", "assigned_loot_ids",
    "secret_hp_override", "terrain_layers", "width_squares", "height_squares",
    "active_map_id", "map_id", "campaign_id", "source_transcript_ids", "target_value"
]


static func find_forbidden_keys(value: Variant, path: String = "$") -> Array[String]:
    var found: Array[String] = []
    if value is Dictionary:
        var dict: Dictionary = value
        for key in dict.keys():
            var k := str(key)
            var child_path := path + "." + k
            if k.to_lower() in FORBIDDEN_PLAYER_KEYS:
                found.append(child_path)
            found.append_array(find_forbidden_keys(dict[key], child_path))
    elif value is Array:
        var arr: Array = value
        for i in range(arr.size()):
            found.append_array(find_forbidden_keys(arr[i], "%s[%d]" % [path, i]))
    return found


static func assert_clean_for_player(payload: Dictionary) -> bool:
    var violations := find_forbidden_keys(payload)
    if violations.size() > 0:
        push_error("PACKET POLICY BLOCKED player payload containing forbidden keys: %s" % ", ".join(PackedStringArray(violations)))
        return false
    return true


## hp_band per sync protocol: players receive ONLY this, never raw hp values.
static func compute_hp_band(current: int, max_hp: int) -> String:
    if current <= 0:
        return "down"
    if max_hp <= 0:
        return "healthy"
    if current * 4 <= max_hp:
        return "critical"
    if current * 2 <= max_hp:
        return "bloodied"
    return "healthy"


static func project_seat_for_player(seat: Dictionary) -> Dictionary:
    return {
        "seat_id": str(seat.get("seat_id", "")),
        "player_name": str(seat.get("player_name", "")),
        "character_id": seat.get("character_id"),
        "figurine_entity_id": seat.get("figurine_entity_id"),
        "connected": bool(seat.get("connected", true)),
        "ready": bool(seat.get("ready", false))
    }


## Visibility rule: 'hidden' entities are OMITTED ENTIRELY (and produce ENTITY_REMOVE
## when hidden). 'revealed_partial' sends public fields without loot labels.
static func project_entity_for_player(entity: Dictionary) -> Dictionary:
    if str(entity.get("visibility", "visible")) == "hidden":
        return {}
    var kind := str(entity.get("kind", "prop"))
    var out := {
        "entity_id": str(entity.get("entity_id", "")),
        "kind": kind,
        "name": str(entity.get("public_name", "")),
        "size_squares": int(entity.get("size_squares", 1)),
        "pos": {
            "x": float((entity.get("pos", {}) as Dictionary).get("x", 0.0)),
            "y": float((entity.get("pos", {}) as Dictionary).get("y", 0.0))
        },
        "conditions": (entity.get("conditions", []) as Array).duplicate(),
        "hp_band": null
    }
    if kind in ["player", "npc", "creature"]:
        var hp: Dictionary = entity.get("hp", {}) if entity.get("hp", {}) is Dictionary else {}
        var secret_override = (entity.get("gm_only", {}) as Dictionary).get("secret_hp_override") if entity.get("gm_only", {}) is Dictionary else null
        var current := int(secret_override) if typeof(secret_override) == TYPE_INT else int(hp.get("current", 0))
        var max_hp := int(hp.get("max", 1))
        out["hp_band"] = compute_hp_band(current, max_hp)
    if entity.get("mini_texture") != null:
        out["mini_texture"] = str(entity.get("mini_texture"))
    if kind == "loot_pile" and str(entity.get("visibility", "visible")) == "visible":
        var labels: Array = []
        var inv: Array = entity.get("inventory", []) if entity.get("inventory", []) is Array else []
        for item in inv:
            if item is Dictionary:
                labels.append(str(item.get("public_label", "Something")))
        out["public_loot_labels"] = labels
    return out


## CANONICAL PROJECTION ENTRY POINT (spec: project_for_player(room_state, peer_id, role)).
## Builds STATE_SNAPSHOT_PLAYER payload from authoritative CampaignState using ONLY
## allowlisted fields. private/gm-only structures are never referenced here.
static func project_for_player(room_state: Dictionary, peer_id: int, role: String) -> Dictionary:
    var meta: Dictionary = room_state.get("session_meta", {}) if room_state.get("session_meta", {}) is Dictionary else {}
    var audio: Dictionary = meta.get("audio_state", {}) if meta.get("audio_state", {}) is Dictionary else {}
    var rules: Dictionary = room_state.get("rules", {}) if room_state.get("rules", {}) is Dictionary else {}

    var public_seats: Array = []
    var raw_seats = room_state.get("seats", [])
    if raw_seats is Array:
        for seat in raw_seats:
            if seat is Dictionary:
                public_seats.append(project_seat_for_player(seat))

    var public_entities: Array = []
    var raw_entities = room_state.get("entities", [])
    if raw_entities is Array:
        for ent in raw_entities:
            if ent is Dictionary:
                var proj := project_entity_for_player(ent)
                if proj.size() > 0:
                    public_entities.append(proj)

    var public_chronicle: Array = []
    var raw_chronicle = room_state.get("chronicle_entries", [])
    if raw_chronicle is Array:
        for entry in raw_chronicle:
            if entry is Dictionary and str(entry.get("audience", "")) == "all":
                public_chronicle.append({
                    "id": str(entry.get("id", "")),
                    "timestamp": str(entry.get("timestamp", "")),
                    "channel": str(entry.get("channel", "story")),
                    "audience": "all",
                    "payload": (entry.get("payload", {}) as Dictionary).duplicate(true)
                })

    var snapshot := {
        "session": {
            "title": str(meta.get("title", "TableChronicle Session")),
            "status": str(meta.get("status", "active")),
            "active_map_token": null,
            "round_number": int(meta.get("round_number", 0)),
            "turn_index": int(meta.get("turn_index", 0)),
            "combat_mode": bool(meta.get("combat_mode", false)),
            "paused": bool(rules.get("paused", false)),
            "audio": {
                "ambience_id": audio.get("ambience_id"),
                "master_volume": float(audio.get("master_volume", 0.8))
            }
        },
        "seats": public_seats,
        "entities": public_entities,
        "chronicle_public": public_chronicle,
        "my_seat_id": "seat_%d" % peer_id if role == "player" else "gm_host",
        "my_character": null
    }
    return snapshot
