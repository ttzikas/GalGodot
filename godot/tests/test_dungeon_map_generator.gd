extends SceneTree
## Headless verification for DungeonMapGenerator + MapState bridge + fog projection.
## Run from godot/:
##   godot --headless --path . -s res://tests/test_dungeon_map_generator.gd

const Gen := preload("res://scripts/map/dungeon_map_generator.gd")
const LanProj := preload("res://scripts/net/lan_projection.gd")
const PacketPolicy := preload("res://networking/packet_policy.gd")

var _passed := 0
var _failed := 0


func _initialize() -> void:
	print("== DungeonMapGenerator tests (rooms_corridors_loops_v1) ==")
	test_determinism()
	test_dimensions()
	test_connectivity_many_seeds()
	test_topology_knobs()
	test_terrain_and_entities()
	test_player_projection_secrecy()
	test_map_state_bridge()
	_write_fixtures()
	print("\nDungeonMapGenerator tests complete: %d passed, %d failed" % [_passed, _failed])
	quit(1 if _failed > 0 else 0)


func _check(cond: bool, label: String) -> void:
	if cond:
		_passed += 1
		print("  PASS  " + label)
	else:
		_failed += 1
		push_error("  FAIL  " + label)


func _tiles(map: Dictionary) -> Array:
	return map["grid"]["terrain_layers"]["tiles"]


func _degree(grid: Array, x: int, y: int) -> int:
	var n := 0
	var dirs: Array[Vector2i] = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
	for d in dirs:
		if Gen.is_walkable(int(grid[y + d.y][x + d.x])):
			n += 1
	return n


func _reachable_ok(map: Dictionary) -> bool:
	var grid := _tiles(map)
	var w := int(map["grid"]["width_squares"])
	var h := int(map["grid"]["height_squares"])
	var spawn := Vector2i(int(map["spawn_point"]["x"]), int(map["spawn_point"]["y"]))
	var total := 0
	for y in range(h):
		for x in range(w):
			if Gen.is_walkable(int(grid[y][x])):
				total += 1
	var dirs: Array[Vector2i] = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
	var seen := {}
	var stack: Array[Vector2i] = [spawn]
	seen["%d,%d" % [spawn.x, spawn.y]] = true
	while not stack.is_empty():
		var cur: Vector2i = stack.pop_back()
		for d in dirs:
			var nx: int = cur.x + d.x
			var ny: int = cur.y + d.y
			if nx < 0 or ny < 0 or nx >= w or ny >= h:
				continue
			var key := "%d,%d" % [nx, ny]
			if seen.has(key) or not Gen.is_walkable(int(grid[ny][nx])):
				continue
			seen[key] = true
			stack.append(Vector2i(nx, ny))
	return seen.size() == total


func _doors_ok(map: Dictionary) -> bool:
	var grid := _tiles(map)
	var w := int(map["grid"]["width_squares"])
	var h := int(map["grid"]["height_squares"])
	for y in range(1, h - 1):
		for x in range(1, w - 1):
			if int(grid[y][x]) == Gen.TileType.DOOR and _degree(grid, x, y) < 2:
				return false
	return true


func _count_tile(map: Dictionary, tile: int) -> int:
	var grid := _tiles(map)
	var n := 0
	for row in grid:
		for v in row:
			if int(v) == tile:
				n += 1
	return n


func _cyclomatic(map: Dictionary) -> int:
	var grid := _tiles(map)
	var w := int(map["grid"]["width_squares"])
	var h := int(map["grid"]["height_squares"])
	var v_count := 0
	var e_count := 0
	for y in range(h):
		for x in range(w):
			if not Gen.is_walkable(int(grid[y][x])):
				continue
			v_count += 1
			if x + 1 < w and Gen.is_walkable(int(grid[y][x + 1])):
				e_count += 1
			if y + 1 < h and Gen.is_walkable(int(grid[y + 1][x])):
				e_count += 1
	return e_count - v_count + 1


func _secret_keys(value: Variant) -> Array[String]:
	var banned := ["gm_only", "stats", "seed", "procedural_seed", "generator",
		"assigned_loot_ids", "dm_notes", "gm_title", "dm_hook_notes", "spawn_point"]
	var found: Array[String] = []
	if value is Dictionary:
		var dict: Dictionary = value
		for k in dict.keys():
			if str(k).to_lower() in banned:
				found.append(str(k))
			found.append_array(_secret_keys(dict[k]))
	elif value is Array:
		for item in value:
			found.append_array(_secret_keys(item))
	return found


func test_determinism() -> void:
	var a := Gen.generate({"seed": 1234})
	var b := Gen.generate({"seed": 1234})
	_check(JSON.stringify(a) == JSON.stringify(b), "same seed -> byte-identical map (seeded shuffle fix)")
	var c := Gen.generate({"seed": 999})
	_check(JSON.stringify(a) != JSON.stringify(c), "different seed -> different map")


func test_dimensions() -> void:
	var m := Gen.generate({"seed": 5, "width_squares": 40, "height_squares": 18})
	_check(int(m["grid"]["width_squares"]) == 41 and int(m["grid"]["height_squares"]) == 19,
		"even/undersized dims forced to odd >= 19 (40x18 -> 41x19)")


func test_connectivity_many_seeds() -> void:
	var seeds: Array[int] = [1, 7, 42, 1234, 99999, 20261231]
	var sizes: Array[Vector2i] = [Vector2i(19, 19), Vector2i(39, 39), Vector2i(61, 41)]
	for sd in seeds:
		for size in sizes:
			var m := Gen.generate({"seed": sd, "width_squares": size.x, "height_squares": size.y})
			var label := "seed %d %dx%d" % [sd, size.x, size.y]
			_check(_reachable_ok(m), label + ": every walkable square reachable from spawn (no stranded region)")
			_check(_doors_ok(m), label + ": no door opens into solid wall (prune fix)")
			_check(_count_tile(m, Gen.TileType.STAIRS_DOWN) == 1, label + ": exactly one stairs-down tile")
			_check(int(m["stats"]["door_count"]) >= 1, label + ": at least one door")
	var big := Gen.generate({"seed": 42})
	_check(int(big["stats"]["room_count"]) >= 3, "default 39x39 yields >= 3 rooms")


func test_topology_knobs() -> void:
	var no_loops := Gen.generate({"seed": 42, "loop_chance": 0.0, "dead_end_prune_ratio": 0.0})
	var loops := Gen.generate({"seed": 42, "loop_chance": 0.5, "dead_end_prune_ratio": 0.0})
	_check(_cyclomatic(loops) > _cyclomatic(no_loops), "loop_chance adds corridor cycles (flanking routes)")
	_check(int(no_loops["stats"]["dead_end_count"]) >= 5, "unpruned maze keeps >= 5 dead ends (branches)")
	var pruned := Gen.generate({"seed": 42, "loop_chance": 0.0, "dead_end_prune_ratio": 0.9})
	_check(int(pruned["stats"]["dead_end_count"]) < int(no_loops["stats"]["dead_end_count"]),
		"dead_end_prune_ratio reduces dead-end count")
	_check(_cyclomatic(pruned) > 0 and _reachable_ok(pruned), "heavy pruning keeps map connected with loops")


func test_terrain_and_entities() -> void:
	var m := Gen.generate({"seed": 42, "moss_chance": 0.5, "water_chance": 0.3})
	var grid := _tiles(m)
	_check(_count_tile(m, Gen.TileType.FLOOR_MOSS) > 0, "moss terrain painted")
	_check(_count_tile(m, Gen.TileType.WATER_SHALLOW) > 0, "shallow water painted")
	var water_ok := true
	var w := int(m["grid"]["width_squares"])
	var h := int(m["grid"]["height_squares"])
	for y in range(1, h - 1):
		for x in range(1, w - 1):
			if int(grid[y][x]) == Gen.TileType.WATER_SHALLOW and _degree(grid, x, y) < 2:
				water_ok = false
	_check(water_ok, "water never floods a degree-1 dead end (passable chokepoints only)")
	var spawn := Vector2i(int(m["spawn_point"]["x"]), int(m["spawn_point"]["y"]))
	_check(int(grid[spawn.y][spawn.x]) == Gen.TileType.FLOOR_STONE, "spawn square is plain flagstone")

	var stairs_pos := Vector2i(-1, -1)
	var braziers := 0
	var chests_hidden := true
	var rubble_ok := true
	var assets_ok := true
	var spawn_clear := true
	for e in m["entities"]:
		var kind := str(e["kind"])
		var asset := str(e["figurine"]["asset"])
		if not (asset.begins_with("res://assets/images/maps/dungeon/") and asset.ends_with(".png")):
			assets_ok = false
		var pos := Vector2i(int(e["position"]["x"]), int(e["position"]["y"]))
		if kind == "prop" and str(e["id"]).begins_with("ent_stairs"):
			stairs_pos = pos
		if kind == "prop" and str(e["id"]).begins_with("ent_brazier"):
			braziers += 1
			if pos == spawn:
				spawn_clear = false
		if kind == "loot":
			if str(e["visibility"]) != "hidden" or (e["gm_only"]["assigned_loot_ids"] as Array).is_empty():
				chests_hidden = false
		if kind == "hazard" and not ("difficult_terrain" in e["conditions"]):
			rubble_ok = false
	_check(int(grid[stairs_pos.y][stairs_pos.x]) == Gen.TileType.STAIRS_DOWN, "stairs entity matches grid stairs tile")
	_check(braziers == int(m["stats"]["room_count"]) - 1, "one brazier per room except the stairs room")
	_check((m["grid"]["lights"] as Array).size() == braziers, "one PointLight2D seed per brazier")
	_check(chests_hidden, "dead-end chests are hidden with GM-only assigned loot")
	_check(rubble_ok, "rubble hazards carry difficult_terrain condition")
	_check(assets_ok, "all entity figurines use res://assets/images/maps/dungeon/*.png")
	_check(spawn_clear, "no brazier prop sits on the spawn square")


func test_player_projection_secrecy() -> void:
	var m := Gen.generate({"seed": 42})
	var p := LanProj.project_map_for_players(m)
	_check(_secret_keys(p).is_empty(), "player map carries no gm_only/stats/seed/generator/loot/spawn keys")
	var loot_leak := false
	for e in p["entities"]:
		if str(e["kind"]) == "loot":
			loot_leak = true
	_check(not loot_leak, "hidden chests stripped from player projection")
	var ent_policy_ok := true
	for e in p["entities"]:
		if not PacketPolicy.find_forbidden_keys(e).is_empty():
			ent_policy_ok = false
	_check(ent_policy_ok, "every projected entity passes PacketPolicy forbidden-key firewall")

	var revealed := {}
	for t in m["grid"]["revealed_tiles"]:
		revealed[str(t)] = true
	var gt := _tiles(m)
	var pt: Array = p["grid"]["terrain_layers"]["tiles"]
	var mask_ok := true
	var preserved := 0
	var w := int(m["grid"]["width_squares"])
	var h := int(m["grid"]["height_squares"])
	for y in range(h):
		for x in range(w):
			if revealed.has("%d,%d" % [x, y]):
				if int(pt[y][x]) != int(gt[y][x]):
					mask_ok = false
				else:
					preserved += 1
			elif int(pt[y][x]) != 0:
				mask_ok = false
	_check(mask_ok and preserved == 25, "fog: 25 revealed tiles preserved, all unrevealed terrain masked to VOID")
	_check(_count_tile(m, Gen.TileType.WALL) > 0 and int(gt[0][0]) == Gen.TileType.WALL,
		"GM source map NOT mutated by projection")
	var lights_ok := true
	for l in p["grid"]["lights"]:
		if not revealed.has("%d,%d" % [int(l["x"]), int(l["y"])]):
			lights_ok = false
	_check(lights_ok, "fog: only revealed brazier lights reach players")
	_check((p["grid"]["lights"] as Array).size() < (m["grid"]["lights"] as Array).size(),
		"at least one unrevealed brazier light withheld from players")

	var m2 := m.duplicate(true)
	m2["grid"]["fog_mode"] = "reveal_all"
	var p2 := LanProj.project_map_for_players(m2)
	_check(JSON.stringify(p2["grid"]["terrain_layers"]) == JSON.stringify(m["grid"]["terrain_layers"]),
		"reveal_all passes full terrain through unmasked")


func test_map_state_bridge() -> void:
	var m := Gen.generate({"seed": 42, "scenario_id": "crypt"})
	var ms := Gen.to_map_state(m, {"scenario_template_id": "crypt", "level_min": 1, "level_max": 3})
	var required := ["map_id", "schema_version", "scenario_template_id", "public_title", "gm_title",
		"level_range", "hook_public", "dm_hook_notes", "ambience", "lighting", "grid",
		"generator", "terrain_layers", "dm_notes", "updated_at"]
	var has_all := true
	for k in required:
		if not ms.has(k):
			has_all = false
	_check(has_all, "MapState has all 15 required schema keys")
	_check(str(ms["schema_version"]) == "1.0.0", "schema_version == 1.0.0")
	_check(str(ms["scenario_template_id"]) in Gen.SCENARIO_TEMPLATES, "scenario_template_id in schema enum")
	_check(str(ms["generator"]["algorithm_id"]) == "rooms_corridors_loops_v1", "generator.algorithm_id matches schema const")
	_check(int(ms["generator"]["procedural_seed"]) == 42, "procedural_seed preserved GM-side")
	_check(int(ms["grid"]["render_scale_px_per_square"]) == 256, "render_scale_px_per_square == 256 (ASSET_LIST standard)")
	_check(not ms.has("entities") and not ms.has("stats") and not ms["grid"].has("revealed_tiles"),
		"MapState excludes entities/stats/revealed_tiles (additionalProperties:false)")
	var lid := str(ms["grid"]["lights"][0]["light_id"])
	_check(int(ms["grid"]["lights"][0]["radius_ft"]) == 20 and bool(ms["grid"]["lights"][0]["lit"]) and lid != "",
		"schema lights: radius_ft=20 (4 squares x 5ft), lit=true, light_id set")
	var cells: Array = ms["terrain_layers"][0]["cells"]
	_check(cells.size() == int(ms["grid"]["width_squares"]) * int(ms["grid"]["height_squares"]),
		"terrain layer emits one cell per grid square (no VOID)")
	var flags_ok := true
	var terrain_enum := ["floor_flagstone", "floor_moss", "wall_masonry", "water_shallow", "door", "rubble",
		"stairs_down", "grass", "dirt", "wood_plank", "lava", "pit"]
	for c in cells:
		var tid := str(c["terrain_id"])
		if not (tid in terrain_enum):
			flags_ok = false
		if not str(c["texture_path"]).begins_with("res://assets/images/"):
			flags_ok = false
		if tid == "wall_masonry" and not (bool(c["blocks_movement"]) and bool(c["blocks_sight"])):
			flags_ok = false
		if tid == "floor_moss" and not bool(c["difficult_terrain"]):
			flags_ok = false
		if tid == "water_shallow" and (not bool(c["difficult_terrain"]) or bool(c["blocks_movement"])):
			flags_ok = false
		if tid == "door" and (not bool(c["blocks_sight"]) or bool(c["blocks_movement"])):
			flags_ok = false
	_check(flags_ok, "terrain cells: valid enum ids, res:// textures, correct movement/sight/difficult flags")
	_check(str(ms["map_id"]).length() >= 3 and str(ms["map_id"]).length() <= 64, "map_id length within 3..64")
	_check(str(ms["updated_at"]).ends_with("Z"), "updated_at is UTC ISO-8601 (Z suffix)")
	var fallback := Gen.to_map_state(Gen.generate({"seed": 1, "scenario_id": "dungeon_crypt"}))
	_check(str(fallback["scenario_template_id"]) == "dungeon", "non-enum scenario_id falls back to 'dungeon' template")


func _write_fixtures() -> void:
	# Dump fixtures for the offline Python jsonschema validator (tools/validate_schemas.py).
	var m := Gen.generate({"seed": 42, "scenario_id": "crypt", "map_name": "Sunken Vaults"})
	var ms := Gen.to_map_state(m, {"scenario_template_id": "crypt"})
	var f := FileAccess.open("/tmp/tc_runtime_map.json", FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(m, "  "))
		f.close()
	var f2 := FileAccess.open("/tmp/tc_map_state.json", FileAccess.WRITE)
	if f2:
		f2.store_string(JSON.stringify(ms, "  "))
		f2.close()
