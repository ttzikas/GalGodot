class_name LanProjection
extends RefCounted
## Pure allowlist projection helpers for GM -> Player LAN sync.
## Companion to networking/packet_policy.gd: packet_policy guards the Phase 1/2 envelope
## protocol (CampaignState shapes, forbidden-key firewall); LanProjection provides the
## map-centric snapshot/roll projections used by the UI-facing NetworkManager facade
## (scripts/autoload/network_manager.gd) — hidden entities, DM notes, secret HP overrides,
## assigned loot tables and hidden roll numbers never enter outbound player payloads.

const PUBLIC_ENTITY_KEYS := [
    "id",
    "kind",
    "name",
    "size_squares",
    "position",
    "visibility",
    "conditions",
    "figurine",
    "inventory_public"
]

const PUBLIC_SEAT_KEYS := [
    "seat_id",
    "player_name",
    "character_id",
    "figurine_entity_id",
    "connected"
]

const PUBLIC_CHRONICLE_KEYS := [
    "id",
    "timestamp",
    "channel",
    "text",
    "actor_name"
]


static func project_snapshot_for_players(campaign: Dictionary) -> Dictionary:
    var meta: Dictionary = campaign.get("session_meta", {})
    var active_map_id := str(meta.get("active_map_id", ""))
    var active_map := _find_map(campaign.get("preloaded_maps", []), active_map_id)

    var projected_seats: Array[Dictionary] = []
    for seat in campaign.get("seats", []):
        if seat is Dictionary:
            projected_seats.append(_pick_allowlist(seat, PUBLIC_SEAT_KEYS))

    var projected_chronicle: Array[Dictionary] = []
    for entry in campaign.get("chronicle_entries", []):
        if entry is Dictionary and str(entry.get("audience", "gm_only")) == "all":
            projected_chronicle.append(_pick_allowlist(entry, PUBLIC_CHRONICLE_KEYS))

    var audio_state: Dictionary = meta.get("audio_state", {})
    return {
        "campaign_id": str(meta.get("campaign_id", "")),
        "title": str(meta.get("title", "")),
        "status": str(meta.get("status", "active")),
        "combat_mode": bool(meta.get("combat_mode", false)),
        "round_number": int(meta.get("round_number", 0)),
        "turn_index": int(meta.get("turn_index", 0)),
        "audio_state": {
            "ambience_id": str(audio_state.get("ambience_id", "")),
            "master_volume": float(audio_state.get("master_volume", 1.0)),
            "muted": bool(audio_state.get("muted", false))
        },
        "seats": projected_seats,
        "active_map": project_map_for_players(active_map),
        "chronicle_entries": projected_chronicle
    }


static func project_map_for_players(map_data: Dictionary) -> Dictionary:
    if map_data.is_empty():
        return {}

    var grid: Dictionary = map_data.get("grid", {})
    var fog_mode := str(grid.get("fog_mode", "fog_of_war"))
    var revealed_tiles: Array = grid.get("revealed_tiles", []) if grid.get("revealed_tiles", []) is Array else []

    # Secrecy (map_state.schema.json): players receive terrain ONLY for explored/visible
    # squares, and light seeds only where revealed - an unrevealed brazier glow would
    # otherwise hint at unexplored rooms. "reveal_all"/"gm_override" pass through.
    var projected_terrain: Dictionary = (grid.get("terrain_layers", {}) as Dictionary).duplicate(true)
    var projected_lights: Array = (grid.get("lights", []) as Array).duplicate(true)
    if fog_mode == "fog_of_war":
        var revealed_lookup := _revealed_lookup(revealed_tiles)
        projected_terrain = _mask_terrain_to_revealed(projected_terrain, revealed_lookup)
        projected_lights = _filter_lights_to_revealed(projected_lights, revealed_lookup)

    var projected_entities: Array[Dictionary] = []
    for entity in map_data.get("entities", []):
        if not (entity is Dictionary):
            continue
        var vis := str(entity.get("visibility", "hidden"))
        if vis == "hidden":
            continue
        var pos: Dictionary = entity.get("position", {})
        if fog_mode == "fog_of_war" and vis != "revealed_partial" and not _is_tile_revealed(pos, revealed_tiles):
            continue
        projected_entities.append(project_entity_for_players(entity))

    return {
        "id": str(map_data.get("id", "")),
        "name": str(map_data.get("name", "")),
        "ambience_id": str(map_data.get("ambience_id", "")),
        "grid": {
            "width_squares": int(grid.get("width_squares", 20)),
            "height_squares": int(grid.get("height_squares", 20)),
            "cell_size_ft": int(grid.get("cell_size_ft", 5)),
            "fog_mode": fog_mode,
            "revealed_tiles": revealed_tiles.duplicate(true),
            "terrain_layers": projected_terrain,
            "lights": projected_lights
        },
        "entities": projected_entities
    }


static func project_entity_for_players(entity: Dictionary) -> Dictionary:
    var out := _pick_allowlist(entity, PUBLIC_ENTITY_KEYS)
    var kind := str(entity.get("kind", "creature"))
    if kind == "creature" or kind == "npc":
        out["hp_band"] = _compute_hp_band(entity)
    if not out.has("inventory_public"):
        out["inventory_public"] = []
    return out


static func project_roll_toast(roll_data: Dictionary, hidden_from_players: bool) -> Dictionary:
    if hidden_from_players:
        return {
            "kind": "gm_hidden",
            "display": "DM rolled",
            "total": null,
            "breakdown": null
        }
    return {
        "kind": str(roll_data.get("kind", "public")),
        "display": str(roll_data.get("display", "Roll")),
        "total": int(roll_data.get("total", 0)),
        "breakdown": str(roll_data.get("breakdown", ""))
    }


static func _compute_hp_band(entity: Dictionary) -> String:
    var hp: Dictionary = entity.get("hp", {})
    var cur := float(hp.get("current", 0))
    var max_hp := maxf(1.0, float(hp.get("max", 1)))
    if cur <= 0.0:
        return "down"
    var ratio := cur / max_hp
    if ratio <= 0.25:
        return "critical"
    if ratio <= 0.5:
        return "bloodied"
    return "healthy"


static func _find_map(maps: Array, target_id: String) -> Dictionary:
    for m in maps:
        if m is Dictionary and str(m.get("id", "")) == target_id:
            return m
    return maps[0] if not maps.is_empty() and maps[0] is Dictionary else {}


static func _is_tile_revealed(pos: Dictionary, revealed_tiles: Array) -> bool:
    var key := "%d,%d" % [int(pos.get("x", -1)), int(pos.get("y", -1))]
    for tile in revealed_tiles:
        if tile is String and tile == key:
            return true
        if tile is Dictionary and "%d,%d" % [int(tile.get("x", -2)), int(tile.get("y", -2))] == key:
            return true
    return false


static func _pick_allowlist(source: Dictionary, keys: Array) -> Dictionary:
    var out := {}
    for k in keys:
        if source.has(k):
            out[k] = source[k] if not (source[k] is Dictionary or source[k] is Array) else source[k].duplicate(true)
    return out


## "x,y" -> true lookup accepting both string keys and {x,y} dict entries.
static func _revealed_lookup(revealed_tiles: Array) -> Dictionary:
    var lookup := {}
    for tile in revealed_tiles:
        if tile is String:
            lookup[str(tile)] = true
        elif tile is Dictionary:
            lookup["%d,%d" % [int(tile.get("x", -2)), int(tile.get("y", -2))]] = true
    return lookup


## Fog mask: unrevealed squares become 0 (VOID / unexplored) in the player copy.
## The GM source map is never mutated (input already deep-duplicated).
static func _mask_terrain_to_revealed(terrain: Dictionary, revealed_lookup: Dictionary) -> Dictionary:
    if not (terrain.get("tiles", null) is Array):
        return terrain
    var tiles: Array = terrain["tiles"]
    var masked: Array = []
    for y in range(tiles.size()):
        var row: Array = tiles[y] if tiles[y] is Array else []
        var out_row: Array = []
        out_row.resize(row.size())
        for x in range(row.size()):
            out_row[x] = int(row[x]) if revealed_lookup.has("%d,%d" % [x, y]) else 0
        masked.append(out_row)
    terrain["tiles"] = masked
    return terrain


## Only light seeds on revealed squares reach players (runtime lights use top-level
## x/y; schema-style lights use pos{x,y} - both supported).
static func _filter_lights_to_revealed(lights: Array, revealed_lookup: Dictionary) -> Array:
    var out: Array = []
    for light in lights:
        if not (light is Dictionary):
            continue
        var lx := int(light.get("x", -1))
        var ly := int(light.get("y", -1))
        if light.get("pos", null) is Dictionary:
            lx = int((light["pos"] as Dictionary).get("x", -1))
            ly = int((light["pos"] as Dictionary).get("y", -1))
        if revealed_lookup.has("%d,%d" % [lx, ly]):
            out.append(light)
    return out
