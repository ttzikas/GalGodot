extends SceneTree
## Headless verification for MapCanvas (scripts/ui/map_canvas.gd).
## Run from godot/:
##   godot --headless --path . -s res://tests/test_map_canvas.gd

const Gen := preload("res://scripts/map/dungeon_map_generator.gd")
const LanProj := preload("res://scripts/net/lan_projection.gd")
const CanvasScript := preload("res://scripts/ui/map_canvas.gd")

var _passed := 0
var _failed := 0
var _canvas: CanvasScript


func _initialize() -> void:
	print("== MapCanvas tests ==")
	_canvas = CanvasScript.new()
	root.add_child(_canvas)
	test_distance_rules()
	test_screen_cell_mapping()
	test_placement_and_undo()
	test_player_guards()
	test_terrain_brush_and_undo()
	test_reveal_and_undo()
	test_movement_rules()
	test_measurement()
	test_input_dedup_and_lock()
	test_hit_testing()
	print("\nMapCanvas tests complete: %d passed, %d failed" % [_passed, _failed])
	quit(1 if _failed > 0 else 0)


func _check(cond: bool, label: String) -> void:
	if cond:
		_passed += 1
		print("  PASS  " + label)
	else:
		_failed += 1
		push_error("  FAIL  " + label)


func _gm_map() -> Dictionary:
	return Gen.generate({"seed": 42, "width_squares": 25, "height_squares": 25})


func _load(gm: bool) -> void:
	var m := _gm_map()
	if gm:
		_canvas.load_map(m, true)
	else:
		_canvas.load_map(LanProj.project_map_for_players(m), false)


func _tiles() -> Array:
	return _canvas.map_data["grid"]["terrain_layers"]["tiles"]


func _walkable_cell_near(c: Vector2i) -> Vector2i:
	var dirs: Array[Vector2i] = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 1)]
	for d in dirs:
		var n: Vector2i = c + d
		if _canvas._is_cell_in_map(n) and _canvas._is_walkable_tile(int(_tiles()[n.y][n.x])):
			return n
	return c


func _find_wall() -> Vector2i:
	var t := _tiles()
	for y in range(t.size()):
		for x in range((t[y] as Array).size()):
			if int(t[y][x]) == 1:
				return Vector2i(x, y)
	return Vector2i(0, 0)


func test_distance_rules() -> void:
	_canvas.distance_mode = CanvasScript.DistanceMode.CHEBYSHEV
	_check(_canvas._distance_ft(Vector2i(0, 0), Vector2i(3, 3)) == 15, "Chebyshev: (3,3) = 15 ft")
	_check(_canvas._distance_ft(Vector2i(2, 2), Vector2i(5, 4)) == 15, "Chebyshev: max-axis rule")
	_canvas.distance_mode = CanvasScript.DistanceMode.ALTERNATING_5_10_5
	_check(_canvas._distance_ft(Vector2i(0, 0), Vector2i(3, 3)) == 20, "2024 diagonals: (3,3) = 5+10+5 = 20 ft")
	_check(_canvas._distance_ft(Vector2i(0, 0), Vector2i(4, 2)) == 25, "2024 diagonals: (4,2) = 2 straight + 5+10 = 25 ft")
	_check(_canvas._distance_ft(Vector2i(0, 0), Vector2i(5, 0)) == 25, "straight line = 25 ft in both modes")
	_check(_canvas._distance_ft(Vector2i(2, 2), Vector2i(2, 2)) == 0, "zero distance")
	_check(_canvas._distance_ft(Vector2i(0, 0), Vector2i(1, 1)) == 5, "first diagonal costs 5 ft")
	_check(_canvas._distance_ft(Vector2i(0, 0), Vector2i(2, 2)) == 15, "second diagonal costs 10 ft")


func test_screen_cell_mapping() -> void:
	_load(true)
	_canvas.pan_offset = Vector2(100, 50)
	_canvas.zoom_level = 0.5
	_check(_canvas._screen_to_cell(Vector2(100, 50)) == Vector2i(0, 0), "screen->cell at pan origin")
	_check(_canvas._screen_to_cell(Vector2(100 + 96 * 0.5 * 3 + 1, 50 + 96 * 0.5 * 2 + 1)) == Vector2i(3, 2),
		"screen->cell honors zoom + pan")
	_canvas.pan_offset = Vector2.ZERO
	_canvas.zoom_level = 1.0


func test_placement_and_undo() -> void:
	_load(true)
	var placed: Array = []
	var removed: Array = []
	var selected: Array = []
	_canvas.entity_placed.connect(func(e: Dictionary, h: bool) -> void: placed.append([e, h]))
	_canvas.entity_removed.connect(func(eid: String) -> void: removed.append(eid))
	_canvas.entity_selected.connect(func(eid: String) -> void: selected.append(eid))
	var template := {"id": "ent_test_chest", "kind": "loot", "name": "Chest", "size_squares": 1,
		"figurine": {"asset": "res://assets/images/maps/dungeon/prop_chest_wood_iron.png", "rim_color": "#B8860B"},
		"gm_only": {"notes": "test", "assigned_loot_ids": []}}
	_canvas.arm_entity_placement(template, true)
	var c := _walkable_cell_near(Vector2i(5, 5))
	var before: int = (_canvas.map_data["entities"] as Array).size()
	_canvas._handle_pointer_down(c, Vector2.ZERO)
	_canvas._handle_pointer_down(c, Vector2.ZERO) # same template again -> unique id
	var ents: Array = _canvas.map_data["entities"]
	_check(ents.size() == before + 2, "GM placement adds entities")
	_check(placed.size() == 2 and bool(placed[0][1]) == true, "entity_placed emitted with hidden flag")
	_check(str(placed[0][0]["visibility"]) == "hidden", "armed-hidden placement is hidden")
	var id0 := str(placed[0][0]["id"])
	var id1 := str(placed[1][0]["id"])
	_check(id0 != id1, "duplicate template ids made unique (fix)")
	_check(selected.size() >= 2 and str(selected[-1]) == id1, "entity_selected emitted on placement")
	_check(_canvas.undo_last_edit() and removed.size() == 1 and str(removed[0]) == id1,
		"undo removes the LAST placed entity and emits entity_removed")
	_check(_canvas._find_entity(id1).is_empty(), "removed entity really gone")
	_check(not _canvas._find_entity(id0).is_empty(), "first placement survives undo of second")


func test_player_guards() -> void:
	_load(false)
	var template := {"id": "ent_hack", "kind": "loot", "name": "x", "size_squares": 1}
	_canvas.arm_entity_placement(template, false)
	var before: int = (_canvas.map_data["entities"] as Array).size()
	_canvas._handle_pointer_down(Vector2i(5, 5), Vector2.ZERO)
	_check((_canvas.map_data["entities"] as Array).size() == before, "player cannot place entities")
	_canvas.arm_terrain_brush(3)
	var t := _tiles()
	var snap := int(t[5][5])
	_canvas._handle_pointer_down(Vector2i(5, 5), Vector2.ZERO)
	_canvas._handle_pointer_move(Vector2i(6, 5))
	_canvas._handle_pointer_up(Vector2i(6, 5))
	_check(int(_tiles()[5][5]) == snap, "player cannot paint terrain")
	var rev_before: int = (_canvas.map_data["grid"]["revealed_tiles"] as Array).size()
	_canvas.reveal_area(Vector2i(10, 10), 3)
	_check((_canvas.map_data["grid"]["revealed_tiles"] as Array).size() == rev_before,
		"player cannot reveal fog (guard inside reveal_area)")
	_check(not _canvas.undo_last_edit(), "player has no undo")


func test_terrain_brush_and_undo() -> void:
	_load(true)
	var painted: Array = []
	_canvas.terrain_painted.connect(func(cells: Array, tt: int) -> void: painted.append([cells, tt]))
	_canvas.arm_terrain_brush(3) # FLOOR_MOSS
	var t := _tiles()
	var start := Vector2i(-1, -1)
	for y in range(3, 20):
		for x in range(3, 20):
			if int(t[y][x]) == 2:
				start = Vector2i(x, y)
				break
		if start != Vector2i(-1, -1):
			break
	var cells: Array[Vector2i] = [start]
	var steps: Array[Vector2i] = [Vector2i(1, 0), Vector2i(2, 0)]
	for d in steps:
		var n: Vector2i = start + d
		if int(t[n.y][n.x]) == 2:
			cells.append(n)
	_canvas._handle_pointer_down(start, Vector2.ZERO)
	for c in cells:
		_canvas._handle_pointer_move(c)
	_canvas._handle_pointer_up(cells[-1])
	_check(painted.size() == 1, "one terrain_painted signal per stroke")
	_check((painted[0][0] as Array).size() == cells.size() and int(painted[0][1]) == 3,
		"stroke reports all painted cells + brush type")
	var all_moss := true
	for c in cells:
		if int(_tiles()[c.y][c.x]) != 3:
			all_moss = false
	_check(all_moss, "cells painted to moss")
	var undo_signals: Array = []
	_canvas.undo_applied.connect(func(kind: String) -> void: undo_signals.append(kind))
	_check(_canvas.undo_last_edit(), "terrain undo works")
	var restored := true
	for c in cells:
		if int(_tiles()[c.y][c.x]) != 2:
			restored = false
	_check(restored and undo_signals == ["terrain"], "undo restores previous tiles + emits undo_applied")


func test_reveal_and_undo() -> void:
	_load(true)
	var revealed_signals: Array = []
	_canvas.fog_revealed.connect(func(cells: Array) -> void: revealed_signals.append(cells))
	var before := _canvas._build_revealed_set(_canvas.map_data["grid"]["revealed_tiles"])
	_canvas.reveal_area(Vector2i(0, 0), 2)
	_check(revealed_signals.size() == 1, "fog_revealed emitted once")
	var added: Array = revealed_signals[0]
	var ok := true
	for c in added:
		var v: Vector2i = c
		if v.x < 0 or v.x > 2 or v.y < 0 or v.y > 2 or before.has("%d,%d" % [v.x, v.y]):
			ok = false
	_check(ok and added.size() > 0, "reveal clamped to map corner, only NEW cells reported")
	var after := _canvas._build_revealed_set(_canvas.map_data["grid"]["revealed_tiles"])
	_check(after.size() == before.size() + added.size(), "revealed set grew by exactly the added cells")
	_canvas.reveal_area(Vector2i(0, 0), 2)
	_check(revealed_signals.size() == 1, "re-revealing the same area emits nothing")
	_check(_canvas.undo_last_edit(), "reveal is undoable")
	var undone := _canvas._build_revealed_set(_canvas.map_data["grid"]["revealed_tiles"])
	_check(undone.size() == before.size(), "undo removes exactly the revealed cells")


func test_movement_rules() -> void:
	_load(true)
	var moves: Array = []
	_canvas.entity_moved.connect(func(eid: String, c: Vector2i) -> void: moves.append([eid, c]))
	var spawn := Vector2i(int(_canvas.map_data["spawn_point"]["x"]), int(_canvas.map_data["spawn_point"]["y"]))
	var a := spawn
	var b := _walkable_cell_near(a)
	_canvas.arm_entity_placement({"id": "ent_ogre", "kind": "creature", "name": "Ogre", "size_squares": 1}, false)
	_canvas._handle_pointer_down(a, Vector2.ZERO)
	_canvas.set_tool_mode(CanvasScript.ToolMode.INSPECT)
	_canvas._handle_pointer_down(a, Vector2.ZERO)
	_check(_canvas.is_dragging_entity, "GM inspect-drag starts on entity")
	_canvas._handle_pointer_move(b)
	_canvas._handle_pointer_up(b)
	_check(moves.size() == 1 and moves[0][1] == b, "GM drag-drop moves entity + emits entity_moved")
	_check(_canvas.undo_last_edit() and moves.size() == 2 and moves[1][1] == a,
		"move undo restores position and re-emits entity_moved")
	# Wall drop snaps back
	var wall := _find_wall()
	_canvas._handle_pointer_down(a, Vector2.ZERO)
	_canvas._handle_pointer_move(wall)
	_canvas._handle_pointer_up(wall)
	_check(int(_canvas._find_entity("ent_ogre")["position"]["x"]) == a.x and moves.size() == 2,
		"drop onto wall snaps back (no signal)")
	# 2x2 footprint into wall blocked
	var t := _tiles()
	var bad_target := Vector2i(-1, -1)
	for y in range(2, 20):
		for x in range(2, 20):
			if _canvas._is_walkable_tile(int(t[y][x])) and int(t[y][x + 1]) == 1:
				bad_target = Vector2i(x, y)
				break
		if bad_target != Vector2i(-1, -1):
			break
	_canvas.arm_entity_placement({"id": "ent_big", "kind": "creature", "name": "Big", "size_squares": 2}, false)
	_canvas._handle_pointer_down(a, Vector2.ZERO)
	_canvas.set_tool_mode(CanvasScript.ToolMode.INSPECT)
	_canvas.selected_entity_id = "ent_big"
	_canvas.is_dragging_entity = true
	_canvas.dragging_entity_id = "ent_big"
	_canvas.drag_preview_cell = bad_target
	_canvas._handle_pointer_up(bad_target)
	_check(int(_canvas._find_entity("ent_big")["position"]["x"]) == a.x,
		"2x2 footprint overlapping a wall is rejected (whole-footprint validation)")

	# Player view: own figurine draggable, creatures not, unrevealed targets blocked.
	# NOTE: LanProjection strips spawn_point from player maps - read it from the GM map.
	var gm := _gm_map()
	var pspawn := Vector2i(int(gm["spawn_point"]["x"]), int(gm["spawn_point"]["y"]))
	_canvas.load_map(LanProj.project_map_for_players(gm), false)
	var pmoves: Array = []
	_canvas.entity_moved.connect(func(eid: String, c: Vector2i) -> void: pmoves.append([eid, c]))
	var pent := {"id": "ent_hero", "kind": "player", "name": "Hero", "size_squares": 1,
		"visibility": "visible", "position": {"x": pspawn.x, "y": pspawn.y}}
	(_canvas.map_data["entities"] as Array).append(pent)
	var pb := _walkable_cell_near(pspawn)
	_canvas.set_tool_mode(CanvasScript.ToolMode.INSPECT)
	_canvas._handle_pointer_down(pspawn, Vector2.ZERO)
	_check(_canvas.is_dragging_entity, "player can drag own 'player' figurine")
	_canvas._handle_pointer_move(pb)
	_canvas._handle_pointer_up(pb)
	_check(pmoves.size() == 1 and pmoves[0][1] == pb, "player move to revealed walkable cell works")
	# unrevealed cell (masked to VOID in projection) rejects the drop
	var unrevealed := Vector2i(-1, -1)
	var pt := _tiles()
	for y in range(1, 24):
		for x in range(1, 24):
			if int(pt[y][x]) == 0:
				unrevealed = Vector2i(x, y)
				break
		if unrevealed != Vector2i(-1, -1):
			break
	_canvas._handle_pointer_down(pb, Vector2.ZERO)
	_canvas._handle_pointer_move(unrevealed)
	_canvas._handle_pointer_up(unrevealed)
	_check(pmoves.size() == 1, "player drop onto unrevealed/fog cell snaps back")


func test_measurement() -> void:
	_load(true)
	var measures: Array = []
	_canvas.measurement_updated.connect(func(a: Vector2i, b: Vector2i, d: int) -> void: measures.append([a, b, d]))
	_canvas.distance_mode = CanvasScript.DistanceMode.ALTERNATING_5_10_5
	_canvas.set_tool_mode(CanvasScript.ToolMode.MEASURE)
	_canvas._handle_pointer_down(Vector2i(2, 2), Vector2.ZERO)
	_canvas._handle_pointer_move(Vector2i(5, 5))
	_canvas._handle_pointer_up(Vector2i(5, 5))
	_check(measures.size() == 3 and int(measures[-1][2]) == 20, "measurement emits down/move/up; (3,3)=20 ft")
	_check(_canvas._measure_visible, "measurement line persists after release")
	_canvas.set_tool_mode(CanvasScript.ToolMode.INSPECT)
	_check(not _canvas._measure_visible, "changing tool clears the measurement")
	_canvas.distance_mode = CanvasScript.DistanceMode.CHEBYSHEV
	_canvas.set_tool_mode(CanvasScript.ToolMode.MEASURE)
	_canvas._handle_pointer_down(Vector2i(2, 2), Vector2.ZERO)
	_canvas._handle_pointer_move(Vector2i(5, 5))
	_check(int(measures[-1][2]) == 15, "Chebyshev mode reports 15 ft for (3,3)")
	_canvas.set_tool_mode(CanvasScript.ToolMode.INSPECT)


func test_input_dedup_and_lock() -> void:
	_load(true)
	_canvas.set_tool_mode(CanvasScript.ToolMode.INSPECT)
	_canvas.pan_offset = Vector2.ZERO
	_canvas.zoom_level = 1.0
	var t0 := InputEventScreenTouch.new()
	t0.index = 0
	t0.pressed = true
	t0.position = Vector2(10, 10) # wall corner, no entity -> no action
	t0.device = 0
	_canvas._gui_input(t0)
	var emu := InputEventScreenDrag.new()
	emu.index = 0
	emu.position = Vector2(30, 10)
	emu.relative = Vector2(20, 0)
	emu.device = InputEvent.DEVICE_ID_EMULATION
	_canvas._gui_input(emu)
	_check(_canvas.pan_offset == Vector2.ZERO, "emulated screen-drag (from mouse) ignored: no double pan")
	var real := InputEventScreenDrag.new()
	real.index = 0
	real.position = Vector2(30, 10)
	real.relative = Vector2(20, 0)
	real.device = 0
	_canvas._gui_input(real)
	_check(_canvas.pan_offset == Vector2(20, 0), "real one-finger drag pans the camera")
	var t1 := InputEventScreenTouch.new()
	t1.index = 0
	t1.pressed = false
	t1.position = Vector2(30, 10)
	t1.device = 0
	_canvas._gui_input(t1)
	# pinch zoom
	var z_before := _canvas.zoom_level
	var ta := InputEventScreenTouch.new(); ta.index = 0; ta.pressed = true; ta.position = Vector2(200, 200); ta.device = 0
	var tb := InputEventScreenTouch.new(); tb.index = 1; tb.pressed = true; tb.position = Vector2(300, 200); tb.device = 0
	_canvas._gui_input(ta); _canvas._gui_input(tb)
	_check(_canvas._pinch_active, "two fingers start pinch")
	var da := InputEventScreenDrag.new(); da.index = 0; da.position = Vector2(150, 200); da.relative = Vector2(-50, 0); da.device = 0
	var db := InputEventScreenDrag.new(); db.index = 1; db.position = Vector2(350, 200); db.relative = Vector2(50, 0); db.device = 0
	_canvas._gui_input(da); _canvas._gui_input(db)
	_check(_canvas.zoom_level > z_before * 1.5, "pinch-apart zooms in (Android)")
	var ua := InputEventScreenTouch.new(); ua.index = 0; ua.pressed = false; ua.position = Vector2(150, 200); ua.device = 0
	var ub := InputEventScreenTouch.new(); ub.index = 1; ub.pressed = false; ub.position = Vector2(350, 200); ub.device = 0
	_canvas._gui_input(ua); _canvas._gui_input(ub)
	# wheel zoom + input lock
	var wheel := InputEventMouseButton.new()
	wheel.button_index = MOUSE_BUTTON_WHEEL_UP
	wheel.pressed = true
	wheel.position = Vector2(360, 360)
	wheel.device = 0
	var z2 := _canvas.zoom_level
	_canvas._gui_input(wheel)
	_check(_canvas.zoom_level > z2, "mouse wheel zooms")
	_canvas.input_locked = true
	_canvas.arm_entity_placement({"id": "ent_locked", "kind": "prop", "name": "x", "size_squares": 1}, false)
	var before: int = (_canvas.map_data["entities"] as Array).size()
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	click.position = Vector2(360, 360)
	click.device = 0
	_canvas._gui_input(click)
	_check((_canvas.map_data["entities"] as Array).size() == before, "input_locked blocks edits (pause lock)")
	var z3 := _canvas.zoom_level
	_canvas._gui_input(wheel)
	_check(_canvas.zoom_level > z3, "camera still works while input_locked")
	_canvas.input_locked = false


func test_hit_testing() -> void:
	_load(true)
	var spawn := Vector2i(int(_canvas.map_data["spawn_point"]["x"]), int(_canvas.map_data["spawn_point"]["y"]))
	_canvas.arm_entity_placement({"id": "ent_secret", "kind": "loot", "name": "Secret", "size_squares": 1}, true)
	_canvas._handle_pointer_down(spawn, Vector2.ZERO)
	(_canvas.map_data["entities"] as Array).append("garbage_non_dict")
	var hit_gm := _canvas._entity_at_cell(spawn)
	_check(str(hit_gm.get("id", "")) == "ent_secret", "GM hit-test finds hidden entity; non-dict entries skipped safely")
	var full := _canvas.map_data.duplicate(true)
	_canvas.load_map(full, false) # player view of a FULL map: defense-in-depth
	var hit_player := _canvas._entity_at_cell(spawn)
	_check(str(hit_player.get("id", "")) != "ent_secret", "player hit-test never returns hidden entities")
	var far := Vector2i(-1, -1)
	var pt := _tiles()
	for y in range(1, 24):
		for x in range(1, 24):
			if int(pt[y][x]) == 0:
				far = Vector2i(x, y)
				break
		if far != Vector2i(-1, -1):
			break
	var stairs := {}
	for e in full["entities"]:
		if e is Dictionary and str(e["id"]).begins_with("ent_stairs"):
			stairs = e
	if not stairs.is_empty():
		var sc := Vector2i(int(stairs["position"]["x"]), int(stairs["position"]["y"]))
		var rev := _canvas._build_revealed_set(_canvas.map_data["grid"]["revealed_tiles"])
		if not rev.has("%d,%d" % [sc.x, sc.y]):
			_check(_canvas._entity_at_cell(sc).is_empty(), "player hit-test skips entities on unrevealed cells")
		else:
			_check(true, "stairs happened to be revealed (skip unrevealed-hit case)")
	# undo cap
	_load(true)
	_canvas.arm_entity_placement({"id": "ent_cap", "kind": "prop", "name": "x", "size_squares": 1}, false)
	for i in range(70):
		_canvas._handle_pointer_down(Vector2i(1 + (i % 20), 1 + int(i / 20.0)), Vector2.ZERO)
	_check(_canvas._undo_stack.size() <= 64, "undo stack capped at 64")
