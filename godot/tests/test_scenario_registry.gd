func test_map_state_bridge() -> void:
	# ... earlier code ...
	var keep := Reg.build_map("castle", 31337)
	_check(str(keep["map_state"]["scenario_template_id"]) == "castle_keep",
		"legacy id 'castle' still yields a schema-valid castle_keep MapState")
	# FIX: renamed 'pass' to 'mp' (pass is a GDScript keyword)
	var mp := Reg.build_map("mountain_pass", 31337)
	_check(str(mp["map_state"]["scenario_template_id"]) == "cave",
		"mountain_pass no longer silently degrades to the dungeon template")