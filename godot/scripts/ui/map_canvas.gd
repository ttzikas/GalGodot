class_name MapCanvas
extends Control
## 5-ft grid tactical map controller for TableChronicle (Godot 4).
## Renders DungeonMapGenerator output using external PNG textures, supports
## GM/Player fog-of-war projections, drag-and-drop placement (with tap-to-arm
## fallback & terrain brush painting), movement-range highlights, and
## 5-ft grid distance measurement (2024 DMG alternating diagonals or Chebyshev).
##
## Hosts inside TableSession's MapViewport (Phase 3). Pure view/controller:
## edits emit signals; the GM authority (NetSession) validates & rebroadcasts.
## Player clients should load the LanProjection-projected map, GM loads the full map.
##
## Fixes over the first draft (covered by tests/test_map_canvas.gd):
##   - Input de-duplication: project.godot enables BOTH emulate_touch_from_mouse and
##     emulate_mouse_from_touch, so every gesture arrived twice (mouse + screen events).
##     Real touch is handled natively (pinch zoom + 2-finger pan added for Android);
##     emulated events (device == InputEvent.DEVICE_ID_EMULATION) are ignored.
##   - Fog is OPAQUE: the draft's 0.86-alpha overlay let unrevealed terrain bleed
##     through at 14%. Unrevealed/VOID cells now draw solid fog with no texture.
##   - Player-view defense-in-depth: entities & movement highlights on unrevealed
##     cells are skipped even if a full map is loaded client-side.
##   - Drops validate the whole footprint: in-bounds, walkable terrain (no walls),
##     and revealed cells for players; invalid drops snap back.
##   - Placed entity ids are unique (duplicate template ids broke undo/hit-testing).
##   - reveal_area/undo emit sync signals (fog_revealed, entity_removed, undo_applied)
##     and reveals are undoable; GM-only guards live inside the mutation functions.
##   - Distance: 2024 DMG alternating-diagonal rule (5/10/5) by default; Chebyshev
##     export available. Movement highlight uses the same rule.
##   - clip_contents keeps the map inside MapViewport; draw loops cull to the view;
##     fit_to_view() frames the map on load; undo stack is capped.

signal entity_placed(entity: Dictionary, hidden: bool)
signal entity_moved(entity_id: String, cell: Vector2i)
signal entity_selected(entity_id: String)
signal entity_removed(entity_id: String)
signal terrain_painted(cells: Array, tile_type: int)
signal fog_revealed(new_cells: Array)
signal measurement_updated(start_cell: Vector2i, end_cell: Vector2i, distance_ft: int)
signal undo_applied(kind: String)

enum ToolMode {
	INSPECT,
	MEASURE,
	PLACE_ENTITY,
	PAINT_TERRAIN,
	REVEAL_FOG
}

## 2024 DMG grid play: first diagonal 5 ft, second 10 ft, alternating.
## CHEBYSHEV treats every diagonal as 5 ft (simplified variant).
enum DistanceMode {
	ALTERNATING_5_10_5,
	CHEBYSHEV
}

const CELL_PX := 96
const FEET_PER_CELL := 5
const MIN_ZOOM := 0.12
const MAX_ZOOM := 3.0
const UNDO_CAP := 64
const FOG_COLOR := Color(0.05, 0.045, 0.04, 1.0)
const PLAYER_DRAGGABLE_KINDS := ["player", "character"]
const FONT_PATH := "res://assets/fonts/EBGaramond.ttf"

@export var tool_mode: ToolMode = ToolMode.INSPECT
@export var distance_mode: DistanceMode = DistanceMode.ALTERNATING_5_10_5
@export var show_grid_lines: bool = true
@export var combat_movement_limit_ft: int = 30
@export var selected_entity_id: String = ""
## Session sets this while paused / not our turn: camera still works, edits don't.
@export var input_locked: bool = false

var map_data: Dictionary = {}
var is_gm_view: bool = false

# Armed / dragged placement state
var armed_entity_template: Dictionary = {}
var armed_place_hidden: bool = false
var armed_terrain_type: int = 2 # DungeonMapGenerator.TileType.FLOOR_STONE
var is_dragging_entity: bool = false
var dragging_entity_id: String = ""
var drag_preview_cell: Vector2i = Vector2i(-1, -1)

# Painting & measurement state
var is_painting_terrain: bool = false
var _painted_cells_this_stroke: Dictionary = {}
var is_measuring: bool = false
var measure_start: Vector2i = Vector2i(-1, -1)
var measure_end: Vector2i = Vector2i(-1, -1)
var _measure_visible: bool = false

# Camera pan / zoom for mobile touch + desktop mouse
var pan_offset: Vector2 = Vector2.ZERO
var zoom_level: float = 1.0
var _is_panning: bool = false
var _pan_last_pos: Vector2 = Vector2.ZERO
var _touches: Dictionary = {}
var _pinch_active: bool = false
var _pinch_prev_dist: float = 0.0
var _pinch_prev_mid: Vector2 = Vector2.ZERO
var _suppress_single: bool = false

# Undo stack for GM map edits (capped)
var _undo_stack: Array[Dictionary] = []

# Texture cache keyed by res:// path (null cached for missing placeholders)
var _texture_cache: Dictionary = {}
var _label_font: Font = null


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	clip_contents = true # keep the map inside MapViewport, never over the HUD
	if ResourceLoader.exists(FONT_PATH):
		var f := ResourceLoader.load(FONT_PATH)
		if f is Font:
			_label_font = f
	if _label_font == null:
		_label_font = ThemeDB.fallback_font


func load_map(new_map_data: Dictionary, gm_view: bool = false) -> void:
	map_data = new_map_data.duplicate(true)
	is_gm_view = gm_view
	selected_entity_id = ""
	armed_entity_template = {}
	_cancel_interactions()
	_measure_visible = false
	measure_start = Vector2i(-1, -1)
	measure_end = Vector2i(-1, -1)
	_undo_stack.clear()
	_touches.clear()
	_pinch_active = false
	_suppress_single = false
	_preload_map_textures()
	call_deferred("fit_to_view")
	queue_redraw()


func set_tool_mode(mode: ToolMode) -> void:
	_cancel_interactions()
	tool_mode = mode
	if mode != ToolMode.MEASURE:
		_measure_visible = false
	queue_redraw()


func arm_entity_placement(template: Dictionary, hidden: bool = false) -> void:
	armed_entity_template = template.duplicate(true)
	armed_place_hidden = hidden
	set_tool_mode(ToolMode.PLACE_ENTITY)


func arm_terrain_brush(tile_type: int) -> void:
	armed_terrain_type = tile_type
	set_tool_mode(ToolMode.PAINT_TERRAIN)


## Frame the whole map in the control (called after load; safe before layout).
func fit_to_view() -> void:
	var grid: Dictionary = map_data.get("grid", {})
	var w := int(grid.get("width_squares", 0))
	var h := int(grid.get("height_squares", 0))
	if w <= 0 or h <= 0 or size.x <= 1.0 or size.y <= 1.0:
		return
	zoom_level = clampf(minf(size.x / (w * CELL_PX), size.y / (h * CELL_PX)), MIN_ZOOM, MAX_ZOOM)
	pan_offset = (size - Vector2(w * CELL_PX, h * CELL_PX) * zoom_level) * 0.5
	queue_redraw()


func reveal_area(center: Vector2i, radius_cells: int = 2) -> void:
	if not is_gm_view:
		return
	var grid: Dictionary = map_data.get("grid", {})
	var w := int(grid.get("width_squares", 0))
	var h := int(grid.get("height_squares", 0))
	var revealed: Array = grid.get("revealed_tiles", [])
	var existing := _build_revealed_set(revealed)
	var added: Array[Vector2i] = []
	var r := maxi(0, radius_cells)
	for dy in range(-r, r + 1):
		for dx in range(-r, r + 1):
			var cx := center.x + dx
			var cy := center.y + dy
			if cx >= 0 and cy >= 0 and cx < w and cy < h:
				var key := "%d,%d" % [cx, cy]
				if not existing.has(key):
					existing[key] = true
					added.append(Vector2i(cx, cy))
	if added.is_empty():
		return
	var next_revealed: Array[String] = []
	for k in existing.keys():
		next_revealed.append(str(k))
	grid["revealed_tiles"] = next_revealed
	map_data["grid"] = grid
	_push_undo({"kind": "reveal", "cells": added})
	fog_revealed.emit(added)
	queue_redraw()


func undo_last_edit() -> bool:
	if not is_gm_view or _undo_stack.is_empty():
		return false
	var action: Dictionary = _undo_stack.pop_back()
	var kind := str(action.get("kind", ""))
	match kind:
		"move":
			var ent := _find_entity(str(action.get("entity_id", "")))
			if not ent.is_empty():
				var prev: Dictionary = action.get("prev_pos", {"x": 0, "y": 0})
				ent["position"] = prev.duplicate(true)
				entity_moved.emit(str(action.get("entity_id", "")),
					Vector2i(int(prev.get("x", 0)), int(prev.get("y", 0))))
		"place":
			var eid := str(action.get("entity_id", ""))
			_remove_entity(eid)
			if selected_entity_id == eid:
				selected_entity_id = ""
			entity_removed.emit(eid)
		"terrain":
			var grid: Dictionary = map_data.get("grid", {})
			var tiles: Array = grid.get("terrain_layers", {}).get("tiles", [])
			var by_type: Dictionary = {}
			for change in action.get("changes", []):
				var c: Vector2i = change["cell"]
				if _in_bounds(c, tiles):
					var pt := int(change["prev_type"])
					tiles[c.y][c.x] = pt
					if not by_type.has(pt):
						by_type[pt] = []
					(by_type[pt] as Array).append(c)
			for pt in by_type.keys():
				terrain_painted.emit(by_type[pt], int(pt))
		"reveal":
			var grid2: Dictionary = map_data.get("grid", {})
			var remaining := _build_revealed_set(grid2.get("revealed_tiles", []))
			for c in action.get("cells", []):
				remaining.erase("%d,%d" % [(c as Vector2i).x, (c as Vector2i).y])
			var next: Array[String] = []
			for k in remaining.keys():
				next.append(str(k))
			grid2["revealed_tiles"] = next
			map_data["grid"] = grid2
	undo_applied.emit(kind)
	queue_redraw()
	return true


func _push_undo(entry: Dictionary) -> void:
	_undo_stack.append(entry)
	while _undo_stack.size() > UNDO_CAP:
		_undo_stack.pop_front()


func _cancel_interactions() -> void:
	is_dragging_entity = false
	dragging_entity_id = ""
	drag_preview_cell = Vector2i(-1, -1)
	is_painting_terrain = false
	_painted_cells_this_stroke.clear()
	is_measuring = false
	queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if map_data.is_empty():
		return

	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.device == InputEvent.DEVICE_ID_EMULATION:
			return # real touch is handled natively below; skip the emulated copy
		var cell := _screen_to_cell(mb.position)
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			_adjust_zoom(1.12, mb.position)
			accept_event()
			return
		if mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			_adjust_zoom(0.89, mb.position)
			accept_event()
			return
		if mb.button_index == MOUSE_BUTTON_MIDDLE:
			_is_panning = mb.pressed
			_pan_last_pos = mb.position
			accept_event()
			return
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if input_locked:
				return
			if mb.pressed:
				_handle_pointer_down(cell, mb.position)
			else:
				_handle_pointer_up(cell)
			accept_event()

	elif event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		if mm.device == InputEvent.DEVICE_ID_EMULATION:
			return
		if _is_panning:
			pan_offset += mm.position - _pan_last_pos
			_pan_last_pos = mm.position
			queue_redraw()
			accept_event()
			return
		if input_locked:
			return
		_handle_pointer_move(_screen_to_cell(mm.position))

	elif event is InputEventScreenTouch:
		var st := event as InputEventScreenTouch
		if st.device == InputEvent.DEVICE_ID_EMULATION:
			return # emulated from mouse; the mouse handlers already ran
		if st.pressed:
			_touches[st.index] = st.position
			if _touches.size() == 2:
				# Second finger: cancel any single-finger edit, switch to pinch.
				_cancel_interactions()
				_begin_pinch()
			elif _touches.size() == 1 and not _suppress_single and not input_locked:
				_handle_pointer_down(_screen_to_cell(st.position), st.position)
		else:
			_touches.erase(st.index)
			if _pinch_active and _touches.size() < 2:
				_pinch_active = false
				_suppress_single = true # leftover finger must not start a new edit
			if _touches.is_empty():
				if not _suppress_single and not input_locked:
					_handle_pointer_up(_screen_to_cell(st.position))
				_suppress_single = false
		accept_event()

	elif event is InputEventScreenDrag:
		var sd := event as InputEventScreenDrag
		if sd.device == InputEvent.DEVICE_ID_EMULATION:
			return
		if not _touches.has(sd.index):
			return
		_touches[sd.index] = sd.position
		if _pinch_active and _touches.size() >= 2:
			var pts := _touches.values()
			var p0: Vector2 = pts[0]
			var p1: Vector2 = pts[1]
			var mid := (p0 + p1) * 0.5
			var dist := maxf(1.0, p0.distance_to(p1))
			var next_zoom := clampf(zoom_level * dist / maxf(1.0, _pinch_prev_dist), MIN_ZOOM, MAX_ZOOM)
			var ratio := next_zoom / zoom_level
			# Keep the world point under the old midpoint under the new midpoint
			# (combined pinch-zoom + two-finger pan).
			pan_offset = mid - (_pinch_prev_mid - pan_offset) * ratio
			zoom_level = next_zoom
			_pinch_prev_dist = dist
			_pinch_prev_mid = mid
			queue_redraw()
		elif _touches.size() == 1 and not _suppress_single:
			if is_dragging_entity or is_measuring or is_painting_terrain:
				if not input_locked:
					_handle_pointer_move(_screen_to_cell(sd.position))
			else:
				pan_offset += sd.relative
				queue_redraw()
		accept_event()


func _begin_pinch() -> void:
	var pts := _touches.values()
	if pts.size() < 2:
		return
	var p0: Vector2 = pts[0]
	var p1: Vector2 = pts[1]
	_pinch_prev_dist = maxf(1.0, p0.distance_to(p1))
	_pinch_prev_mid = (p0 + p1) * 0.5
	_pinch_active = true


func _handle_pointer_down(cell: Vector2i, _screen_pos: Vector2) -> void:
	if not _is_cell_in_map(cell):
		return

	match tool_mode:
		ToolMode.MEASURE:
			is_measuring = true
			measure_start = cell
			measure_end = cell
			_measure_visible = true
			measurement_updated.emit(measure_start, measure_end, _distance_ft(measure_start, measure_end))
			queue_redraw()

		ToolMode.PLACE_ENTITY:
			if not is_gm_view or armed_entity_template.is_empty():
				return
			_place_armed_entity(cell)

		ToolMode.PAINT_TERRAIN:
			if not is_gm_view:
				return
			is_painting_terrain = true
			_painted_cells_this_stroke.clear()
			_paint_cell(cell)

		ToolMode.REVEAL_FOG:
			if not is_gm_view:
				return
			reveal_area(cell, 2)

		ToolMode.INSPECT:
			var hit := _entity_at_cell(cell)
			if not hit.is_empty():
				selected_entity_id = str(hit.get("id", ""))
				entity_selected.emit(selected_entity_id)
				if is_gm_view or str(hit.get("kind", "")) in PLAYER_DRAGGABLE_KINDS:
					is_dragging_entity = true
					dragging_entity_id = selected_entity_id
					drag_preview_cell = cell
			else:
				if selected_entity_id != "":
					selected_entity_id = ""
					entity_selected.emit("")
			queue_redraw()


func _handle_pointer_move(cell: Vector2i) -> void:
	if is_dragging_entity:
		if _is_cell_in_map(cell):
			drag_preview_cell = cell
			queue_redraw()
		return

	if is_measuring and _is_cell_in_map(cell):
		if cell != measure_end:
			measure_end = cell
			measurement_updated.emit(measure_start, measure_end, _distance_ft(measure_start, measure_end))
			queue_redraw()
		return

	if is_painting_terrain and _is_cell_in_map(cell):
		_paint_cell(cell)


func _handle_pointer_up(cell: Vector2i) -> void:
	if is_dragging_entity:
		var ent := _find_entity(dragging_entity_id)
		var target := drag_preview_cell if _is_cell_in_map(drag_preview_cell) else cell
		# Footprint-validated drop: walls / out-of-bounds / unrevealed (player) snap back.
		if not ent.is_empty() and _can_drop(ent, target):
			var prev_pos: Dictionary = ent.get("position", {"x": 0, "y": 0}).duplicate(true)
			var prev_cell := Vector2i(int(prev_pos.get("x", 0)), int(prev_pos.get("y", 0)))
			if prev_cell != target:
				if is_gm_view:
					_push_undo({"kind": "move", "entity_id": dragging_entity_id, "prev_pos": prev_pos})
				ent["position"] = {"x": target.x, "y": target.y}
				entity_moved.emit(dragging_entity_id, target)
		is_dragging_entity = false
		dragging_entity_id = ""
		drag_preview_cell = Vector2i(-1, -1)
		queue_redraw()

	if is_painting_terrain:
		is_painting_terrain = false
		if not _painted_cells_this_stroke.is_empty():
			var changes: Array[Dictionary] = []
			var cells_out: Array[Vector2i] = []
			for k in _painted_cells_this_stroke.keys():
				var entry: Dictionary = _painted_cells_this_stroke[k]
				changes.append(entry)
				cells_out.append(entry["cell"])
			_push_undo({"kind": "terrain", "changes": changes})
			terrain_painted.emit(cells_out, armed_terrain_type)
		_painted_cells_this_stroke.clear()

	if is_measuring:
		is_measuring = false
		measurement_updated.emit(measure_start, measure_end, _distance_ft(measure_start, measure_end))


func _place_armed_entity(cell: Vector2i) -> void:
	if not is_gm_view or armed_entity_template.is_empty():
		return
	var ent := armed_entity_template.duplicate(true)
	# Unique id: placing the same template twice must not collide (undo/hit-test by id).
	var base := str(ent.get("id", ""))
	if base == "":
		base = "ent"
	var eid := base
	var n := 2
	while not _find_entity(eid).is_empty():
		eid = "%s_%d" % [base, n]
		n += 1
	ent["id"] = eid
	ent["position"] = {"x": cell.x, "y": cell.y}
	ent["visibility"] = "hidden" if armed_place_hidden else "visible"

	var entities: Array = map_data.get("entities", [])
	entities.append(ent)
	map_data["entities"] = entities

	_push_undo({"kind": "place", "entity_id": eid})
	selected_entity_id = eid
	entity_placed.emit(ent, armed_place_hidden)
	entity_selected.emit(eid)
	queue_redraw()


func _paint_cell(cell: Vector2i) -> void:
	if not is_gm_view:
		return
	var key := "%d,%d" % [cell.x, cell.y]
	if _painted_cells_this_stroke.has(key):
		return
	var grid: Dictionary = map_data.get("grid", {})
	var tiles: Array = grid.get("terrain_layers", {}).get("tiles", [])
	if not _in_bounds(cell, tiles):
		return
	var prev_type := int(tiles[cell.y][cell.x])
	if prev_type == armed_terrain_type:
		return
	tiles[cell.y][cell.x] = armed_terrain_type
	_painted_cells_this_stroke[key] = {"cell": cell, "prev_type": prev_type}
	queue_redraw()


func _draw() -> void:
	if map_data.is_empty():
		return

	var grid: Dictionary = map_data.get("grid", {})
	var w := int(grid.get("width_squares", 0))
	var h := int(grid.get("height_squares", 0))
	var tiles: Array = grid.get("terrain_layers", {}).get("tiles", [])
	var asset_paths: Dictionary = grid.get("terrain_layers", {}).get("asset_paths", {})
	var fog_mode := str(grid.get("fog_mode", "fog_of_war"))
	var player_fog := not is_gm_view and fog_mode == "fog_of_war"
	var revealed_set := _build_revealed_set(grid.get("revealed_tiles", []))

	draw_set_transform(pan_offset, 0.0, Vector2.ONE * zoom_level)

	# View culling: only draw cells intersecting the control rect (mobile perf).
	var world_min := (Vector2.ZERO - pan_offset) / zoom_level
	var world_max := (size - pan_offset) / zoom_level
	var x0 := maxi(0, int(floor(world_min.x / CELL_PX)))
	var y0 := maxi(0, int(floor(world_min.y / CELL_PX)))
	var x1 := mini(w - 1, int(floor(world_max.x / CELL_PX)))
	var y1 := mini(h - 1, int(floor(world_max.y / CELL_PX)))

	# 1. Terrain tiles. Fog cells draw OPAQUE with no texture underneath:
	# the draft's 0.86-alpha overlay leaked 14% of unrevealed layout to players.
	for y in range(y0, y1 + 1):
		for x in range(x0, x1 + 1):
			var rect := Rect2(x * CELL_PX, y * CELL_PX, CELL_PX, CELL_PX)
			var t_type := int(tiles[y][x]) if y < tiles.size() and x < (tiles[y] as Array).size() else 1
			var fogged := t_type == 0 or (player_fog and not revealed_set.has("%d,%d" % [x, y]))
			if fogged:
				draw_rect(rect, FOG_COLOR)
				continue
			var tex := _get_texture(str(asset_paths.get(t_type, asset_paths.get(str(t_type), ""))))
			if tex != null:
				draw_texture_rect(tex, rect, false)
			else:
				draw_rect(rect, Color(0.22, 0.19, 0.17) if t_type == 1 else Color(0.36, 0.33, 0.29))

	# 2. Optional 5-ft grid overlay (bounds are public; lines leak nothing).
	if show_grid_lines and x1 >= x0 and y1 >= y0:
		var line_color := Color(0.85, 0.72, 0.45, 0.22)
		for x in range(x0, x1 + 2):
			draw_line(Vector2(x * CELL_PX, y0 * CELL_PX), Vector2(x * CELL_PX, (y1 + 1) * CELL_PX), line_color, 1.5)
		for y in range(y0, y1 + 2):
			draw_line(Vector2(x0 * CELL_PX, y * CELL_PX), Vector2((x1 + 1) * CELL_PX, y * CELL_PX), line_color, 1.5)

	# 3. Movement range highlight for the selected entity (same distance rule as
	# measurement; players only see it on revealed cells).
	var selected := _find_entity(selected_entity_id)
	if not selected.is_empty():
		var pos: Dictionary = selected.get("position", {})
		var center := Vector2i(int(pos.get("x", 0)), int(pos.get("y", 0)))
		var radius_cells := int(ceil(combat_movement_limit_ft / float(FEET_PER_CELL)))
		for dy in range(-radius_cells, radius_cells + 1):
			for dx in range(-radius_cells, radius_cells + 1):
				var c := center + Vector2i(dx, dy)
				if not _is_cell_in_map(c):
					continue
				if player_fog and not revealed_set.has("%d,%d" % [c.x, c.y]):
					continue
				if _distance_ft(center, c) <= combat_movement_limit_ft:
					draw_rect(Rect2(c.x * CELL_PX, c.y * CELL_PX, CELL_PX, CELL_PX), Color(0.22, 0.68, 0.45, 0.18))

	# 4. Entities & miniatures. GM sees hidden ones ghosted; players never do,
	# and never on unrevealed cells (defense-in-depth on top of LanProjection).
	for ent in map_data.get("entities", []):
		if not (ent is Dictionary):
			continue
		var eid := str(ent.get("id", ""))
		var vis := str(ent.get("visibility", "visible"))
		if not is_gm_view and vis == "hidden":
			continue
		var epos: Dictionary = ent.get("position", {})
		var cell := Vector2i(int(epos.get("x", 0)), int(epos.get("y", 0)))
		if player_fog and not revealed_set.has("%d,%d" % [cell.x, cell.y]):
			continue
		if is_dragging_entity and eid == dragging_entity_id and _is_cell_in_map(drag_preview_cell):
			cell = drag_preview_cell

		var size_sq := maxi(1, int(ent.get("size_squares", 1)))
		var erect := Rect2(cell.x * CELL_PX, cell.y * CELL_PX, size_sq * CELL_PX, size_sq * CELL_PX)
		var fig: Dictionary = ent.get("figurine", {})
		var tex := _get_texture(str(fig.get("asset", "")))
		var alpha := 0.55 if (is_gm_view and vis == "hidden") else 1.0
		var tint := Color(1, 1, 1, alpha)
		if tex != null:
			draw_texture_rect(tex, erect.grow(-6.0), false, tint)
		else:
			draw_rect(erect.grow(-8.0), Color(0.30, 0.24, 0.16, alpha))
		var rim := Color.from_string(str(fig.get("rim_color", "#B8860B")), Color.GOLD)
		rim.a = alpha
		draw_rect(erect.grow(-4.0), rim, false, 3.0 if eid == selected_entity_id else 2.0)

	# 5. Measurement line + label. Persists after release until the tool changes.
	if _measure_visible and measure_start != Vector2i(-1, -1):
		var p0 := Vector2(measure_start) * CELL_PX + Vector2.ONE * (CELL_PX * 0.5)
		var p1 := Vector2(measure_end) * CELL_PX + Vector2.ONE * (CELL_PX * 0.5)
		var mc := Color(0.98, 0.82, 0.35, 0.95)
		draw_line(p0, p1, mc, 5.0)
		draw_circle(p0, 8.0, mc)
		draw_circle(p1, 10.0, mc)
		if _label_font != null:
			draw_string(_label_font, p1 + Vector2(14, -14),
				"%d ft" % _distance_ft(measure_start, measure_end),
				HORIZONTAL_ALIGNMENT_LEFT, -1, 28, mc)

	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _preload_map_textures() -> void:
	var asset_paths: Dictionary = map_data.get("grid", {}).get("terrain_layers", {}).get("asset_paths", {})
	for path in asset_paths.values():
		_get_texture(str(path))
	for ent in map_data.get("entities", []):
		if ent is Dictionary:
			_get_texture(str((ent.get("figurine", {}) as Dictionary).get("asset", "")))


func _get_texture(path: String) -> Texture2D:
	if path == "":
		return null
	if _texture_cache.has(path):
		return _texture_cache[path]
	# House rule: check ResourceLoader.exists before loading placeholder assets.
	if ResourceLoader.exists(path):
		var res := ResourceLoader.load(path)
		if res is Texture2D:
			_texture_cache[path] = res
			return res
	_texture_cache[path] = null
	return null


func _screen_to_cell(screen_pos: Vector2) -> Vector2i:
	var world_pos := (screen_pos - pan_offset) / maxf(0.1, zoom_level)
	return Vector2i(floori(world_pos.x / CELL_PX), floori(world_pos.y / CELL_PX))


func _adjust_zoom(factor: float, anchor: Vector2) -> void:
	var next_zoom := clampf(zoom_level * factor, MIN_ZOOM, MAX_ZOOM)
	var ratio := next_zoom / zoom_level
	pan_offset = anchor - (anchor - pan_offset) * ratio
	zoom_level = next_zoom
	queue_redraw()


func _is_cell_in_map(cell: Vector2i) -> bool:
	var grid: Dictionary = map_data.get("grid", {})
	return cell.x >= 0 and cell.y >= 0 and cell.x < int(grid.get("width_squares", 0)) and cell.y < int(grid.get("height_squares", 0))


func _in_bounds(cell: Vector2i, tiles: Array) -> bool:
	return cell.y >= 0 and cell.y < tiles.size() and cell.x >= 0 and cell.x < (tiles[cell.y] as Array).size()


func _is_walkable_tile(t: int) -> bool:
	# Matches DungeonMapGenerator.is_walkable: floor/moss/water/door/stairs.
	return t >= 2 and t <= 6


## Whole-footprint drop validation: in bounds, every cell walkable, and (players
## only) every cell revealed. Invalid drops snap back instead of teleporting
## miniatures into walls or off the map.
func _can_drop(ent: Dictionary, target: Vector2i) -> bool:
	var size_sq := maxi(1, int(ent.get("size_squares", 1)))
	var grid: Dictionary = map_data.get("grid", {})
	var tiles: Array = grid.get("terrain_layers", {}).get("tiles", [])
	var player_fog := not is_gm_view and str(grid.get("fog_mode", "fog_of_war")) == "fog_of_war"
	var revealed := _build_revealed_set(grid.get("revealed_tiles", [])) if player_fog else {}
	for dy in range(size_sq):
		for dx in range(size_sq):
			var c := target + Vector2i(dx, dy)
			if not _in_bounds(c, tiles):
				return false
			if not _is_walkable_tile(int(tiles[c.y][c.x])):
				return false
			if player_fog and not revealed.has("%d,%d" % [c.x, c.y]):
				return false
	return true


func _distance_ft(a: Vector2i, b: Vector2i) -> int:
	var dx := absi(a.x - b.x)
	var dy := absi(a.y - b.y)
	if distance_mode == DistanceMode.CHEBYSHEV:
		return maxi(dx, dy) * FEET_PER_CELL
	# 2024 DMG alternating diagonals: 1st diagonal 5 ft, 2nd 10 ft, 3rd 5 ft...
	var diag := mini(dx, dy)
	var straight := maxi(dx, dy) - diag
	@warning_ignore("integer_division")
	var pairs := diag / 2
	return straight * FEET_PER_CELL + pairs * (3 * FEET_PER_CELL) + (diag % 2) * FEET_PER_CELL


func _entity_at_cell(cell: Vector2i) -> Dictionary:
	var entities: Array = map_data.get("entities", [])
	var grid: Dictionary = map_data.get("grid", {})
	var player_fog := not is_gm_view and str(grid.get("fog_mode", "fog_of_war")) == "fog_of_war"
	var revealed := _build_revealed_set(grid.get("revealed_tiles", [])) if player_fog else {}
	for i in range(entities.size() - 1, -1, -1):
		if not (entities[i] is Dictionary):
			continue
		var ent: Dictionary = entities[i]
		if not is_gm_view and str(ent.get("visibility", "visible")) == "hidden":
			continue
		var pos: Dictionary = ent.get("position", {})
		var origin := Vector2i(int(pos.get("x", 0)), int(pos.get("y", 0)))
		if player_fog and not revealed.has("%d,%d" % [origin.x, origin.y]):
			continue
		var size_sq := maxi(1, int(ent.get("size_squares", 1)))
		if Rect2i(origin, Vector2i(size_sq, size_sq)).has_point(cell):
			return ent
	return {}


func _find_entity(entity_id: String) -> Dictionary:
	if entity_id == "":
		return {}
	for ent in map_data.get("entities", []):
		if ent is Dictionary and str(ent.get("id", "")) == entity_id:
			return ent
	return {}


func _remove_entity(entity_id: String) -> void:
	var entities: Array = map_data.get("entities", [])
	for i in range(entities.size() - 1, -1, -1):
		if entities[i] is Dictionary and str(entities[i].get("id", "")) == entity_id:
			entities.remove_at(i)
			return


func _build_revealed_set(revealed_tiles: Array) -> Dictionary:
	var out := {}
	for entry in revealed_tiles:
		if entry is String:
			out[entry] = true
		elif entry is Dictionary:
			out["%d,%d" % [int(entry.get("x", -1)), int(entry.get("y", -1))]] = true
	return out
