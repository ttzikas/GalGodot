extends SceneTree
## Layout regression for the character creator at phone size (720x1280).
## Run: godot --headless --path . -s res://tests/test_character_layout.gd
##
## IMPORTANT (-s script mode): autoload globals (GameState/SaveManager/SaveStore)
## are NOT resolvable when this test script itself compiles, so the scene must be
## loaded INSIDE _run() (deferred), never via a class-level `const preload`.
## A class-level preload compiles character_creator.gd too early and fails with
## "Identifier not found: GameState", leaving a script-less node.
## Mirrors the proven pattern in tests/test_table_session.gd.

const CREATOR_SCENE := "res://scenes/character/character_creator.tscn"

var _passed := 0
var _failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _autoload(node_name: String, path: String) -> Node:
	var n = root.get_node_or_null(node_name)
	if n == null:
		n = load(path).new()
		n.name = node_name
		root.add_child(n)
	return n


func _run() -> void:
	print("== Character creator layout tests ==")
	_autoload("SaveStore", "res://scripts/core/save_store.gd")
	_autoload("GameState", "res://scripts/autoload/game_state.gd")
	_autoload("SaveManager", "res://scripts/autoload/save_manager.gd")
	var packed := load(CREATOR_SCENE) as PackedScene
	if packed == null:
		_check(false, "character_creator.tscn loads")
		_finish()
		return
	_check(true, "character_creator.tscn loads")
	await _check_size(packed, Vector2i(720, 1280), true)
	await _check_size(packed, Vector2i(1280, 800), false)
	_finish()


func _finish() -> void:
	print("\nCharacter layout tests complete: %d passed, %d failed" % [_passed, _failed])
	quit(1 if _failed > 0 else 0)



func _check_size(packed: PackedScene, sz: Vector2i, expect_stacked: bool) -> void:
	root.size = sz
	var c := packed.instantiate()
	root.add_child(c)
	await process_frame
	await process_frame
	var label := "%dx%d" % [sz.x, sz.y]

	var buttons: Array[Button] = []
	_collect_buttons(c, buttons)
	var built := buttons.size() >= 2
	_check(built, label + ": creator built its buttons")

	var max_h := 0.0
	for b in buttons:
		max_h = maxf(max_h, b.size.y)
	_check(built and max_h <= 160.0,
		label + ": no button taller than 160px (was ~1900px), max=%.0f" % max_h)

	var scrolls: Array[ScrollContainer] = []
	_collect_scrolls(c, scrolls)
	_check(not scrolls.is_empty(), label + ": form lives inside a ScrollContainer")

	var edits: Array[LineEdit] = []
	_collect_edits(c, edits)
	_check(not edits.is_empty(), label + ": identity fields exist")
	if not edits.is_empty():
		var first: LineEdit = edits[0]
		_check(first.size.x > 50.0 and first.size.x <= float(sz.x),
			label + ": first field has a sane on-screen width (%.0fpx)" % first.size.x)
		_check(first.global_position.y >= 0.0 and first.global_position.y < 4000.0,
			label + ": first field is reachable by scrolling (y=%.0f)" % first.global_position.y)

	var split: BoxContainer = null
	var boxes: Array[BoxContainer] = []
	_collect_boxes(c, boxes)
	for b in boxes:
		if b.get_child_count() == 2 and b.get_child(0) is VBoxContainer and b.get_child(1) is VBoxContainer:
			split = b
			break
	_check(split != null, label + ": two-column split container exists")
	if split != null:
		var stacked := split is VBoxContainer
		_check(stacked == expect_stacked,
			label + (": columns stacked vertically" if expect_stacked else ": two-column desktop split"))

	c.queue_free()
	await process_frame


func _collect_buttons(n: Node, out: Array[Button]) -> void:
	if n is Button:
		out.append(n)
	for ch in n.get_children():
		_collect_buttons(ch, out)


func _collect_scrolls(n: Node, out: Array[ScrollContainer]) -> void:
	if n is ScrollContainer:
		out.append(n)
	for ch in n.get_children():
		_collect_scrolls(ch, out)


func _collect_edits(n: Node, out: Array[LineEdit]) -> void:
	if n is LineEdit:
		out.append(n)
	for ch in n.get_children():
		_collect_edits(ch, out)


func _collect_boxes(n: Node, out: Array[BoxContainer]) -> void:
	if n is BoxContainer:
		out.append(n)
	for ch in n.get_children():
		_collect_boxes(ch, out)


func _check(cond: bool, label: String) -> void:
	if cond:
		_passed += 1
		print("  PASS  " + label)
	else:
		_failed += 1
		push_error("  FAIL  " + label)
