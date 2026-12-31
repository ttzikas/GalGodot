class_name DungeonMapGenerator
extends RefCounted
## Procedural 5-ft grid dungeon generator for TableChronicle (Godot 4).
## Produces non-trivial layouts with rooms, winding corridors, branches,
## loops, dead ends, doorways, stairs, and map-ready entity/light seeds
## aligned with `ASSET_LIST.md` (`res://assets/images/maps/dungeon/`).
##
## Algorithm id: "rooms_corridors_loops_v1" (matches map_state.schema.json const).

enum TileType {
	VOID = 0,
	WALL = 1,
	FLOOR_STONE = 2,
	FLOOR_MOSS = 3,
	WATER_SHALLOW = 4,
	DOOR = 5,
	STAIRS_DOWN = 6
}

const ALGORITHM_ID := "rooms_corridors_loops_v1"

const SCENARIO_TEMPLATES := [
	"dungeon", "forest", "tavern", "city", "cave", "castle_keep",
	"ruins", "dragon_lair", "crypt", "swamp", "wizard_tower", "ship_deck"
]

const ASSET_PATHS := {
	TileType.FLOOR_STONE: "res://assets/images/maps/dungeon/tile_dungeon_floor_stone.png",
	TileType.FLOOR_MOSS: "res://assets/images/maps/dungeon/tile_dungeon_floor_moss.png",
	TileType.WATER_SHALLOW: "res://assets/images/maps/dungeon/tile_dungeon_water_shallow.png",
	TileType.WALL: "res://assets/images/maps/dungeon/tile_dungeon_wall_masonry.png",
	TileType.DOOR: "res://assets/images/maps/dungeon/prop_door_iron_wood.png",
	TileType.STAIRS_DOWN: "res://assets/images/maps/dungeon/prop_stairs_stone_down.png"
}

const PROP_BRAZIER := "res://assets/images/maps/dungeon/prop_brazier_lit.png"
const PROP_RUBBLE := "res://assets/images/maps/dungeon/prop_rubble_pile.png"
const PROP_CHEST := "res://assets/images/maps/dungeon/prop_chest_wood_iron.png"

const TERRAIN_IDS := {
	TileType.FLOOR_STONE: "floor_flagstone",
	TileType.FLOOR_MOSS: "floor_moss",
	TileType.WALL: "wall_masonry",
	TileType.WATER_SHALLOW: "water_shallow",
	TileType.DOOR: "door",
	TileType.STAIRS_DOWN: "stairs_down"
}


static func is_walkable(tile: int) -> bool:
	return tile == TileType.FLOOR_STONE or tile == TileType.FLOOR_MOSS \
		or tile == TileType.WATER_SHALLOW or tile == TileType.DOOR or tile == TileType.STAIRS_DOWN


static func generate(config: Dictionary = {}) -> Dictionary:
	var width := maxi(19, int(config.get("width_squares", 39)))
	var height := maxi(19, int(config.get("height_squares", 39)))
	if width % 2 == 0:
		width += 1
	if height % 2 == 0:
		height += 1

	var seed_val := absi(int(config.get("seed", Time.get_ticks_usec())))
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_val

	var room_attempts := int(config.get("room_attempts", 45))
	var loop_chance := clampf(float(config.get("loop_chance", 0.14)), 0.0, 0.5)
	var moss_chance := clampf(float(config.get("moss_chance", 0.22)), 0.0, 0.8)
	var water_chance := clampf(float(config.get("water_chance", 0.08)), 0.0, 0.4)
	var scenario_id := str(config.get("scenario_id", "dungeon_crypt"))
	var map_name := str(config.get("map_name", "Sunken Vaults"))
	var ambience_id := str(config.get("ambience_id", "amb_dungeon_deep"))

	var grid: Array = _create_grid(width, height, TileType.WALL)
	var region_grid: Array = _create_grid(width, height, 0)
	var rooms: Array[Rect2i] = []
	var current_region := 0

	# 1. Carve non-overlapping odd-aligned rooms
	for _i in range(room_attempts):
		var rw := rng.randi_range(2, 4) * 2 + 1
		var rh := rng.randi_range(2, 4) * 2 + 1
		var max_rx := maxi(1, (width - rw - 1) / 2)
		var max_ry := maxi(1, (height - rh - 1) / 2)
		var rx := rng.randi_range(0, max_rx) * 2 + 1
		var ry := rng.randi_range(0, max_ry) * 2 + 1
		var rect := Rect2i(rx, ry, rw, rh).grow(1)

		var overlaps := false
		for existing in rooms:
			if existing.intersects(rect):
				overlaps = true
				break
		if overlaps:
			continue

		rooms.append(rect)
		current_region += 1
		for y in range(ry, ry + rh):
			for x in range(rx, rx + rw):
				grid[y][x] = TileType.FLOOR_STONE
				region_grid[y][x] = current_region

	# 2. Carve winding maze corridors
	for y in range(1, height - 1, 2):
		for x in range(1, width - 1, 2):
			if grid[y][x] != TileType.WALL:
				continue
			current_region += 1
			_carve_maze(grid, region_grid, Vector2i(x, y), current_region, rng)

	# 3. Connect regions via connectors
	var connectors := _find_connectors(grid, region_grid, width, height)
	var parent := {}
	for r in range(1, current_region + 1):
		parent[r] = r

	var door_count := 0
	var open_connectors: Array[Vector2i] = []
	for conn in connectors:
		var regs := _adjacent_regions(region_grid, conn, width, height)
		if regs.size() < 2:
			continue
		var first_root := _find_root(parent, regs[0])
		var needs_open := false
		for r in regs:
			if _find_root(parent, r) != first_root:
				needs_open = true
				break
		if needs_open:
			for r in regs:
				var rr := _find_root(parent, r)
				if rr != first_root:
					parent[rr] = first_root
			grid[conn.y][conn.x] = TileType.DOOR
			door_count += 1
		else:
			open_connectors.append(conn)

	# Add intentional loops
	_shuffle_seeded(open_connectors, rng)
	var loop_count := 0
	for conn in open_connectors:
		if rng.randf() < loop_chance and _is_valid_loop_connector(grid, conn):
			grid[conn.y][conn.x] = TileType.FLOOR_STONE
			loop_count += 1

	# 4. Choose spawn + connected exit
	var start_pos := _room_center(rooms[0]) if not rooms.is_empty() else Vector2i(1, 1)
	var exit_pos: Vector2i
	if rooms.size() > 1:
		exit_pos = _room_center(rooms.back())
	else:
		exit_pos = _farthest_walkable(grid, width, height, start_pos)
	grid[exit_pos.y][exit_pos.x] = TileType.STAIRS_DOWN

	# 5. Prune dead ends
	var prune_ratio := clampf(float(config.get("dead_end_prune_ratio", 0.35)), 0.0, 0.9)
	var room_mask := _build_room_mask(rooms, width, height)
	_prune_dead_ends(grid, room_mask, width, height, prune_ratio, rng)
	var dead_ends := _collect_dead_ends(grid, room_mask, width, height)

	# 6. Paint thematic terrain
	for y in range(1, height - 1):
		for x in range(1, width - 1):
			if grid[y][x] != TileType.FLOOR_STONE:
				continue
			var roll := rng.randf()
			if roll < water_chance and _touches_floor_cluster_safe(grid, x, y):
				grid[y][x] = TileType.WATER_SHALLOW
			elif roll < water_chance + moss_chance:
				grid[y][x] = TileType.FLOOR_MOSS
	grid[start_pos.y][start_pos.x] = TileType.FLOOR_STONE

	# 7. Entities + lights
	var lights: Array[Dictionary] = []
	var entities: Array[Dictionary] = []

	entities.append({
		"id": "ent_stairs_down_1",
		"kind": "prop",
		"name": "Descending Stone Stairs",
		"size_squares": 1,
		"position": {"x": exit_pos.x, "y": exit_pos.y},
		"visibility": "visible",
		"conditions": [],
		"figurine": {"asset": ASSET_PATHS[TileType.STAIRS_DOWN], "rim_color": "#C29B38"},
		"inventory_public": [],
		"gm_only": {"notes": "Leads to deeper dungeon level.", "assigned_loot_ids": []}
	})

	var brazier_idx := 0
	for room in rooms:
		var center := _room_center(room)
		if center == exit_pos:
			continue
		var brazier_pos := center
		if brazier_pos == start_pos:
			brazier_pos += Vector2i(1, 1)
		brazier_idx += 1
		lights.append({
			"id": "light_brazier_%d" % brazier_idx,
			"x": brazier_pos.x,
			"y": brazier_pos.y,
			"radius_squares": 4.0,
			"color": "#FFB454",
			"energy": 1.15,
			"flicker": true
		})
		entities.append({
			"id": "ent_brazier_%d" % brazier_idx,
			"kind": "prop",
			"name": "Iron Brazier",
			"size_squares": 1,
			"position": {"x": brazier_pos.x, "y": brazier_pos.y},
			"visibility": "visible",
			"conditions": [],
			"figurine": {"asset": PROP_BRAZIER, "rim_color": "#D97724"},
			"inventory_public": [],
			"gm_only": {"notes": "Warm torchlight; can be extinguished.", "assigned_loot_ids": []}
		})

	var chest_idx := 0
	for pos in dead_ends:
		if pos == start_pos or pos == exit_pos:
			continue
		if rng.randf() < 0.55:
			chest_idx += 1
			entities.append({
				"id": "ent_chest_%d" % chest_idx,
				"kind": "loot",
				"name": "Iron-Bound Chest",
				"size_squares": 1,
				"position": {"x": pos.x, "y": pos.y},
				"visibility": "hidden",
				"conditions": [],
				"figurine": {"asset": PROP_CHEST, "rim_color": "#B8860B"},
				"inventory_public": [],
				"gm_only": {
					"notes": "Locked or trapped; reveal when players search.",
					"assigned_loot_ids": ["loot_coins_gp", "loot_potion_healing"]
				}
			})
		else:
			entities.append({
				"id": "ent_rubble_%d_%d" % [pos.x, pos.y],
				"kind": "hazard",
				"name": "Collapsed Masonry",
				"size_squares": 1,
				"position": {"x": pos.x, "y": pos.y},
				"visibility": "visible",
				"conditions": ["difficult_terrain"],
				"figurine": {"asset": PROP_RUBBLE, "rim_color": "#7A6A58"},
				"inventory_public": [],
				"gm_only": {"notes": "Costs +5 ft movement per 5-ft square.", "assigned_loot_ids": []}
			})

	var revealed_tiles: Array[String] = []
	for dy in range(-2, 3):
		for dx in range(-2, 3):
			var tx := start_pos.x + dx
			var ty := start_pos.y + dy
			if tx >= 0 and ty >= 0 and tx < width and ty < height:
				revealed_tiles.append("%d,%d" % [tx, ty])

	var walkable_squares := 0
	for y in range(height):
		for x in range(width):
			if is_walkable(int(grid[y][x])):
				walkable_squares += 1

	return {
		"id": "map_%s_%d" % [scenario_id, seed_val],
		"scenario_id": scenario_id,
		"name": map_name,
		"ambience_id": ambience_id,
		"spawn_point": {"x": start_pos.x, "y": start_pos.y},
		"stats": {
			"room_count": rooms.size(),
			"dead_end_count": dead_ends.size(),
			"door_count": door_count,
			"loop_count": loop_count,
			"walkable_squares": walkable_squares,
			"seed": seed_val
		},
		"grid": {
			"width_squares": width,
			"height_squares": height,
			"cell_size_ft": 5,
			"fog_mode": "fog_of_war",
			"revealed_tiles": revealed_tiles,
			"terrain_layers": {
				"tiles": grid,
				"asset_paths": ASSET_PATHS
			},
			"lights": lights
		},
		"entities": entities
	}


static func to_map_state(map: Dictionary, config: Dictionary = {}) -> Dictionary:
	var grid: Dictionary = map.get("grid", {})
	var stats: Dictionary = map.get("stats", {})
	var width := int(grid.get("width_squares", 39))
	var height := int(grid.get("height_squares", 39))
	var seed_val := absi(int(stats.get("seed", 0)))
	var tiles: Array = (grid.get("terrain_layers", {}) as Dictionary).get("tiles", [])

	var template := str(config.get("scenario_template_id", ""))
	if not (template in SCENARIO_TEMPLATES):
		var sid := str(map.get("scenario_id", "dungeon"))
		template = sid if sid in SCENARIO_TEMPLATES else "dungeon"

	var public_title := str(config.get("public_title", str(map.get("name", "Generated Dungeon")))).left(64)
	var gm_title := str(config.get("gm_title", public_title + " - GM layout")).left(96)
	var lvl_min := clampi(int(config.get("level_min", 1)), 1, 20)
	var lvl_max := clampi(int(config.get("level_max", 3)), lvl_min, 20)

	var schema_lights: Array[Dictionary] = []
	for light in grid.get("lights", []):
		if not (light is Dictionary):
			continue
		schema_lights.append({
			"light_id": str(light.get("id", "light")),
			"pos": {"x": float(light.get("x", 0)), "y": float(light.get("y", 0))},
			"radius_ft": clampi(int(round(float(light.get("radius_squares", 4.0)) * 5.0)), 0, 120),
			"color_hex": str(light.get("color", "#FFB454")),
			"lit": true
		})

	var cells: Array[Dictionary] = []
	for y in range(height):
		for x in range(width):
			var tile := int(tiles[y][x])
			if tile == TileType.VOID:
				continue
			cells.append({
				"x": x,
				"y": y,
				"terrain_id": TERRAIN_IDS[tile],
				"texture_path": ASSET_PATHS[tile],
				"difficult_terrain": tile == TileType.FLOOR_MOSS or tile == TileType.WATER_SHALLOW,
				"blocks_movement": tile == TileType.WALL,
				"blocks_sight": tile == TileType.WALL or tile == TileType.DOOR
			})

	var map_id := ("map_%s_%d" % [template, seed_val]).left(64)
	return {
		"map_id": map_id,
		"schema_version": "1.0.0",
		"scenario_template_id": template,
		"public_title": public_title,
		"gm_title": gm_title,
		"level_range": {"min": lvl_min, "max": lvl_max},
		"hook_public": str(config.get("hook_public", "")),
		"dm_hook_notes": str(config.get("dm_hook_notes", "")),
		"ambience": {
			"ambience_id": str(map.get("ambience_id", "amb_dungeon_deep")),
			"volume": clampf(float(config.get("ambience_volume", 0.7)), 0.0, 1.0)
		},
		"lighting": {
			"ambient_darkness": clampf(float(config.get("ambient_darkness", 0.85)), 0.0, 1.0),
			"ambient_tint_hex": str(config.get("ambient_tint_hex", "#1b2030")),
			"firelight_glow": bool(config.get("firelight_glow", true))
		},
		"grid": {
			"width_squares": width,
			"height_squares": height,
			"cell_size_ft": 5,
			"fog_mode": str(grid.get("fog_mode", "fog_of_war")),
			"lights": schema_lights,
			"render_scale_px_per_square": 256
		},
		"generator": {
			"algorithm_id": ALGORITHM_ID,
			"procedural_seed": seed_val,
			"room_count_target": clampi(int(stats.get("room_count", 3)), 3, 80),
			"branch_factor": clampf(float(config.get("branch_factor", 2.0)), 1.0, 6.0),
			"loop_chance": clampf(float(config.get("loop_chance", 0.14)), 0.0, 1.0),
			"dead_end_ratio": clampf(float(config.get("dead_end_prune_ratio", 0.35)), 0.0, 1.0)
		},
		"terrain_layers": [
			{"layer_id": "base", "name": "terrain", "cells": cells}
		],
		"dm_notes": str(config.get("dm_notes", "Procedural layout; regenerate GM-side from the generator block.")),
		"updated_at": Time.get_datetime_string_from_system(true, false) + "Z"
	}


static func _create_grid(width: int, height: int, fill_value) -> Array:
	var grid: Array = []
	grid.resize(height)
	for y in range(height):
		var row: Array = []
		row.resize(width)
		row.fill(fill_value)
		grid[y] = row
	return grid


static func _carve_maze(
	grid: Array,
	region_grid: Array,
	start: Vector2i,
	region_id: int,
	rng: RandomNumberGenerator
) -> void:
	var stack: Array[Vector2i] = [start]
	grid[start.y][start.x] = TileType.FLOOR_STONE
	region_grid[start.y][start.x] = region_id

	var dirs: Array[Vector2i] = [Vector2i(0, -2), Vector2i(2, 0), Vector2i(0, 2), Vector2i(-2, 0)]
	while not stack.is_empty():
		var cell: Vector2i = stack.back()
		var candidates: Array[Vector2i] = []
		for d in dirs:
			var nx: int = cell.x + d.x
			var ny: int = cell.y + d.y
			if ny > 0 and ny < grid.size() - 1 and nx > 0 and nx < grid[0].size() - 1:
				if grid[ny][nx] == TileType.WALL:
					candidates.append(d)
		if candidates.is_empty():
			stack.pop_back()
			continue
		var chosen: Vector2i = candidates[rng.randi() % candidates.size()]
		var mid := cell + (chosen / 2)
		var next := cell + chosen
		grid[mid.y][mid.x] = TileType.FLOOR_STONE
		region_grid[mid.y][mid.x] = region_id
		grid[next.y][next.x] = TileType.FLOOR_STONE
		region_grid[next.y][next.x] = region_id
		stack.append(next)


static func _find_connectors(grid: Array, region_grid: Array, width: int, height: int) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for y in range(1, height - 1):
		for x in range(1, width - 1):
			if grid[y][x] != TileType.WALL:
				continue
			var regs := _adjacent_regions(region_grid, Vector2i(x, y), width, height)
			if regs.size() >= 2:
				out.append(Vector2i(x, y))
	return out


static func _adjacent_regions(region_grid: Array, pos: Vector2i, width: int, height: int) -> Array[int]:
	var found := {}
	var offsets: Array[Vector2i] = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
	for o in offsets:
		var nx: int = pos.x + o.x
		var ny: int = pos.y + o.y
		if nx >= 0 and ny >= 0 and nx < width and ny < height:
			var r := int(region_grid[ny][nx])
			if r > 0:
				found[r] = true
	var keys: Array[int] = []
	for k in found.keys():
		keys.append(int(k))
	return keys


static func _find_root(parent: Dictionary, x: int) -> int:
	var cur := x
	while int(parent[cur]) != cur:
		parent[cur] = parent[parent[cur]]
		cur = int(parent[cur])
	return cur


static func _is_valid_loop_connector(grid: Array, pos: Vector2i) -> bool:
	var horiz := int(grid[pos.y][pos.x - 1]) != TileType.WALL and int(grid[pos.y][pos.x + 1]) != TileType.WALL
	var vert := int(grid[pos.y - 1][pos.x]) != TileType.WALL and int(grid[pos.y + 1][pos.x]) != TileType.WALL
	return horiz != vert


static func _shuffle_seeded(arr: Array, rng: RandomNumberGenerator) -> void:
	for i in range(arr.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp = arr[i]
		arr[i] = arr[j]
		arr[j] = tmp


static func _farthest_walkable(grid: Array, width: int, height: int, origin: Vector2i) -> Vector2i:
	var dist := {}
	var queue: Array[Vector2i] = [origin]
	dist["%d,%d" % [origin.x, origin.y]] = 0
	var far := origin
	var far_d := 0
	var dirs: Array[Vector2i] = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
	while not queue.is_empty():
		var cur: Vector2i = queue.pop_front()
		var cd := int(dist["%d,%d" % [cur.x, cur.y]])
		for d in dirs:
			var nx: int = cur.x + d.x
			var ny: int = cur.y + d.y
			if nx < 0 or ny < 0 or nx >= width or ny >= height:
				continue
			var key := "%d,%d" % [nx, ny]
			if dist.has(key) or not is_walkable(int(grid[ny][nx])):
				continue
			dist[key] = cd + 1
			if cd + 1 > far_d:
				far_d = cd + 1
				far = Vector2i(nx, ny)
			queue.append(Vector2i(nx, ny))
	return far


static func _build_room_mask(rooms: Array, width: int, height: int) -> Array:
	var mask := _create_grid(width, height, false)
	for room in rooms:
		var inner: Rect2i = (room as Rect2i).grow(-1)
		for y in range(inner.position.y, inner.position.y + inner.size.y):
			for x in range(inner.position.x, inner.position.x + inner.size.x):
				mask[y][x] = true
	return mask


static func _adjacent_to_door_or_stairs(grid: Array, x: int, y: int) -> bool:
	var dirs: Array[Vector2i] = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
	for d in dirs:
		var t := int(grid[y + d.y][x + d.x])
		if t == TileType.DOOR or t == TileType.STAIRS_DOWN:
			return true
	return false


static func _prune_dead_ends(
	grid: Array,
	room_mask: Array,
	width: int,
	height: int,
	prune_ratio: float,
	rng: RandomNumberGenerator
) -> void:
	var changed := true
	while changed:
		changed = false
		for y in range(1, height - 1):
			for x in range(1, width - 1):
				if grid[y][x] != TileType.FLOOR_STONE:
					continue
				if room_mask[y][x]:
					continue
				if _adjacent_to_door_or_stairs(grid, x, y):
					continue
				if _open_neighbor_count(grid, x, y) == 1 and rng.randf() < prune_ratio:
					grid[y][x] = TileType.WALL
					changed = true


static func _collect_dead_ends(grid: Array, room_mask: Array, width: int, height: int) -> Array[Vector2i]:
	var ends: Array[Vector2i] = []
	for y in range(1, height - 1):
		for x in range(1, width - 1):
			if grid[y][x] != TileType.FLOOR_STONE:
				continue
			if room_mask[y][x]:
				continue
			if _open_neighbor_count(grid, x, y) == 1:
				ends.append(Vector2i(x, y))
	return ends


static func _open_neighbor_count(grid: Array, x: int, y: int) -> int:
	var count := 0
	var dirs: Array[Vector2i] = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
	for d in dirs:
		if is_walkable(int(grid[y + d.y][x + d.x])):
			count += 1
	return count


static func _touches_floor_cluster_safe(grid: Array, x: int, y: int) -> bool:
	return _open_neighbor_count(grid, x, y) >= 2


static func _room_center(room: Rect2i) -> Vector2i:
	var inner := room.grow(-1)
	return Vector2i(inner.position.x + inner.size.x / 2, inner.position.y + inner.size.y / 2)