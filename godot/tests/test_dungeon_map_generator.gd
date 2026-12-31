extends SceneTree
## Headless verification for DungeonMapGenerator (scripts/map/dungeon_map_generator.gd).
## Run from godot/:
##   godot --headless --path . -s res://tests/test_dungeon_map_generator.gd

const Gen := preload("res://scripts/map/dungeon_map_generator.gd")

var _passed := 0
var _failed := 0


func _initialize() -> void:
	print("== DungeonMapGenerator tests ==")
	test_determinism()
	test_dimensions()
	test_connectivity_many_seeds()
	test_topology_knobs()
	test_terrain_and_entities()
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
	# FIX: typed Array[Vector2i] prevents Variant inference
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
	var seen := {}
	var stack: Array[Vector2i] = [spawn]
	seen["%d,%d" % [spawn.x, spawn.y]] = true
	while not stack.is_empty():
		var cur: Vector2i = stack.pop_back()
		# FIX: typed Array[Vector2i] prevents Variant inference
		var dirs: Array[Vector2i] = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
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
	# FIX: typed arrays prevent Variant inference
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