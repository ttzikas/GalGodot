extends SceneTree
## Layout regression for the character creator at phone size (720x1280).
## The gap review found a ~1900px-tall button and a blank form on phones that
## headless logic tests never caught. This test instantiates the REAL scene and
## measures rendered control sizes.
## Run: godot --headless --path . -s res://tests/test_character_layout.gd

const CreatorScene := preload("res://scenes/character/character_creator.tscn")

var _passed := 0
var _failed := 0


func _initialize() -> void:
	_run()


func _run() -> void:
	print("== Character creator layout tests ==")
	await _check_size(Vector2i(720, 1280), true)
	await _check_size(Vector2i(1280, 800), false)
	print("\nCharacter layout tests complete: %d passed, %d failed" % [_passed, _failed])
	quit(1 if _failed > 0 else 0)


func _check_size(sz: Vector2i, expect_stacked: bool) -> void:
	root.size = sz
	var c := CreatorScene.instantiate()
	root.add_child(c)
	await process_frame
	await process_frame
	var label := "%dx%d" % [sz.x, sz.y]

	var buttons: Array[Button] = []
	_collect_buttons(c, buttons)
	_check(buttons.size() >= 2, label + ": creator built its buttons")
	var max_h := 0.0
	for b in buttons:
		max_h = maxf(max_h, b.size.y)
	_check(max_h <= 160.0, label + ": no button taller than 160px (was ~1900px), max=%.0f" % max_h)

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

	var has_hbox_split := false
	for child in c.find_children("*", "HBoxContainer", true, false):
		if child.get_child_count() == 2 and child.get_child(0) is VBoxContainer and child.get_child(1) is VBoxContainer:
			has_hbox_split = true
	_check(has_hbox_split != expect_stacked,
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


func _check(cond: bool, label: String) -> void:
	if cond:
		_passed += 1
		print("  PASS  " + label)
	else:
		_failed += 1
		push_error("  FAIL  " + label)
