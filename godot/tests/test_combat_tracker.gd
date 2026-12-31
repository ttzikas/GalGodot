extends SceneTree
## Headless verification for CombatTracker (scripts/rules/combat_tracker.gd).
## Run from godot/:
##   godot --headless --path . -s res://tests/test_combat_tracker.gd

const CT := preload("res://scripts/rules/combat_tracker.gd")

var _passed := 0
var _failed := 0
var _events: Array = []
var _tracker: CT


func _initialize() -> void:
	print("== CombatTracker tests ==")
	test_initiative_order()
	test_turn_cycle_and_round()
	test_skip_dead_and_defeated()
	test_economy()
	test_damage_and_temp()
	test_player_down_and_death_saves()
	test_creature_defeat_xp()
	test_healing()
	test_award_xp()
	test_add_remove_combatant()
	test_undo()
	print("\nCombatTracker tests complete: %d passed, %d failed" % [_passed, _failed])
	quit(1 if _failed > 0 else 0)


func _check(cond: bool, label: String) -> void:
	if cond:
		_passed += 1
		print("  PASS  " + label)
	else:
		_failed += 1
		push_error("  FAIL  " + label)


func _new_tracker() -> void:
	_tracker = CT.new()
	_events = []
	_tracker.combat_event_logged.connect(_on_event)


func _on_event(channel: String, audience: String, text: String) -> void:
	_events.append({"channel": channel, "audience": audience, "text": text})


func _pc(id: String, name: String, initiative: int, dex: int = 0) -> Dictionary:
	return {
		"id": id, "name": name, "kind": "player", "initiative": initiative,
		"dex_mod": dex, "speed_ft": 30,
		"hp": {"current": 10, "max": 10, "temp": 0}
	}


func _mob(id: String, name: String, initiative: int, xp: int) -> Dictionary:
	return {
		"id": id, "name": name, "kind": "creature", "initiative": initiative,
		"dex_mod": 0, "speed_ft": 30, "xp_value": xp,
		"hp": {"current": 8, "max": 8, "temp": 0}
	}


func _order_ids() -> Array:
	var out: Array = []
	for c in _tracker.state["combatants"]:
		if c is Dictionary:
			out.append(str(c["id"]))
	return out


func test_initiative_order() -> void:
	_new_tracker()
	var input: Array = [_pc("a", "Zed", 10, 0), _pc("b", "Amy", 20, 0), _pc("c", "Bob", 10, 3), _pc("d", "Ann", 10, 0)]
	_tracker.start_combat(input)
	var ids := _order_ids()
	# b(20) first; then init-10 group by dex: c(dex3); then dex0 by name: Ann before Zed
	_check(ids.size() == 4, "four combatants registered")
	_check(str(ids[0]) == "b", "highest initiative first")
	_check(str(ids[1]) == "c", "initiative tie broken by dex_mod")
	_check(str(ids[2]) == "d" and str(ids[3]) == "a", "dex tie broken by name ascending")
	_check(bool(_tracker.state["active"]) and int(_tracker.state["round"]) == 1, "combat active at round 1")


func test_turn_cycle_and_round() -> void:
	_new_tracker()
	_tracker.start_combat([_pc("a", "A", 20), _pc("b", "B", 10)])
	_check(int(_tracker.state["turn_index"]) == 0, "starts at top of initiative")
	_tracker.next_turn()
	_check(int(_tracker.state["turn_index"]) == 1 and int(_tracker.state["round"]) == 1, "advance within round")
	_tracker.next_turn()
	_check(int(_tracker.state["turn_index"]) == 0 and int(_tracker.state["round"]) == 2, "wrap increments round")


func test_skip_dead_and_defeated() -> void:
	_new_tracker()
	_tracker.start_combat([_pc("a", "A", 30), _mob("m", "M", 20, 50), _pc("b", "B", 10)])
	# defeat the creature
	_tracker.apply_damage("m", 99)
	_check(bool(_tracker._find_combatant("m")["defeated"]), "creature marked defeated at 0 HP")
	# kill the second player via death saves
	_tracker._find_combatant("b")["status"] = "dead"
	_tracker.next_turn() # from A: should skip m(defeated) and b(dead) -> back to A, round 2
	_check(int(_tracker.state["turn_index"]) == 0, "skips defeated creature and dead player")
	_check(int(_tracker.state["round"]) == 2, "round advanced while skipping")


func test_economy() -> void:
	_new_tracker()
	_tracker.start_combat([_pc("a", "A", 20)])
	var r1: Dictionary = _tracker.spend_economy("a", "action")
	var r2: Dictionary = _tracker.spend_economy("a", "action")
	_check(bool(r1["ok"]) and not bool(r2["ok"]), "action usable once per turn")
	var rb: Dictionary = _tracker.spend_economy("a", "bonus_action")
	var rb2: Dictionary = _tracker.spend_economy("a", "bonus_action")
	_check(bool(rb["ok"]) and not bool(rb2["ok"]), "bonus action usable once per turn")
	var rr: Dictionary = _tracker.spend_economy("a", "reaction")
	var rr2: Dictionary = _tracker.spend_economy("a", "reaction")
	_check(bool(rr["ok"]) and not bool(rr2["ok"]), "reaction usable once per turn")
	var mv: Dictionary = _tracker.spend_economy("a", "movement", 20)
	_check(bool(mv["ok"]), "movement spend of 20 ft succeeds")
	var econ: Dictionary = _tracker._find_combatant("a")["economy"]
	_check(int(econ["movement_remaining_ft"]) == 10, "30 - 20 = 10 ft remaining")
	var too_far: Dictionary = _tracker.spend_economy("a", "movement", 50)
	_check(not bool(too_far["ok"]), "insufficient movement rejected")
	# economy resets on next turn
	_tracker.next_turn() # wraps back to A
	var econ2: Dictionary = _tracker._find_combatant("a")["economy"]
	_check(bool(econ2["action_available"]) and int(econ2["movement_remaining_ft"]) == 30, "economy resets on new turn")


func test_damage_and_temp() -> void:
	_new_tracker()
	_tracker.start_combat([_pc("a", "A", 20)])
	_tracker._find_combatant("a")["hp"]["temp"] = 5
	_tracker.apply_damage("a", 7)
	var hp: Dictionary = _tracker._find_combatant("a")["hp"]
	_check(int(hp["temp"]) == 0 and int(hp["current"]) == 8, "temp HP absorbs before real HP")
	_tracker.apply_damage("a", 8)
	_check(int(_tracker._find_combatant("a")["hp"]["current"]) == 0, "damage floors at 0")
	_check(str(_tracker._find_combatant("a")["status"]) == "unconscious", "player at 0 HP is unconscious")


func test_player_down_and_death_saves() -> void:
	_new_tracker()
	_tracker.start_combat([_pc("a", "A", 20)])
	_tracker.apply_damage("a", 99) # unconscious at 0
	_tracker.apply_damage("a", 1) # damage while down -> 1 failure
	_check(int(_tracker._find_combatant("a")["death_saves"]["failures"]) == 1, "damage while down adds 1 failure")
	_tracker.apply_damage("a", 1, true) # crit while down -> +2 failures = 3 -> dead
	_check(int(_tracker._find_combatant("a")["death_saves"]["failures"]) == 3, "crit while down adds 2 failures")
	_check(str(_tracker._find_combatant("a")["status"]) == "dead", "3 failures = dead")
	# record_death_save path
	_new_tracker()
	_tracker.start_combat([_pc("b", "B", 20)])
	_tracker.apply_damage("b", 99)
	_tracker.record_death_save("b", false)
	_tracker.record_death_save("b", false)
	_tracker.record_death_save("b", false)
	_check(str(_tracker._find_combatant("b")["status"]) == "dead", "three failed saves = dead")
	_new_tracker()
	_tracker.start_combat([_pc("c", "C", 20)])
	_tracker.apply_damage("c", 99)
	_tracker.record_death_save("c", false, true) # nat 20
	_check(int(_tracker._find_combatant("c")["hp"]["current"]) == 1, "nat 20 restores 1 HP")
	_check(str(_tracker._find_combatant("c")["status"]) == "active", "nat 20 returns to active")


func test_creature_defeat_xp() -> void:
	_new_tracker()
	_tracker.start_combat([_pc("a", "A", 20), _mob("m", "Orc", 10, 100)])
	_tracker.apply_damage("m", 99)
	_check(int(_tracker.state["xp_pool"]) == 100, "defeated creature adds xp_value to pool")
	_check(bool(_tracker._find_combatant("m")["defeated"]), "creature defeated flag set")


func test_healing() -> void:
	_new_tracker()
	_tracker.start_combat([_pc("a", "A", 20)])
	_tracker.apply_damage("a", 6)
	_tracker.apply_healing("a", 4)
	_check(int(_tracker._find_combatant("a")["hp"]["current"]) == 8, "healing restores HP")
	_tracker.apply_healing("a", 99)
	_check(int(_tracker._find_combatant("a")["hp"]["current"]) == 10, "healing clamps to max")
	_tracker.apply_damage("a", 99) # unconscious
	_check(str(_tracker._find_combatant("a")["status"]) == "unconscious", "down before heal")
	_tracker.apply_healing("a", 3)
	_check(str(_tracker._find_combatant("a")["status"]) == "active", "healing revives unconscious player")
	_check(int(_tracker._find_combatant("a")["death_saves"]["failures"]) == 0, "revival resets death saves")


func test_award_xp() -> void:
	_new_tracker()
	_tracker.start_combat([_pc("a", "A", 20), _mob("m1", "Orc", 10, 100), _mob("m2", "Wolf", 5, 50)])
	_tracker.apply_damage("m1", 99)
	_tracker.apply_damage("m2", 99)
	_check(int(_tracker.state["xp_pool"]) == 150, "pool accumulates both defeats")
	var result: Dictionary = _tracker.award_party_xp(["p1", "p2"])
	_check(int(result["per_member"]) == 75, "150 XP split between 2 = 75 each")
	_check(int(_tracker.state["xp_pool"]) == 0, "pool emptied after award")
	_check(int(_tracker.state["xp_awarded_total"]) == 150, "awarded total recorded")


func test_add_remove_combatant() -> void:
	_new_tracker()
	_tracker.start_combat([_pc("a", "A", 20), _pc("c", "C", 5)])
	_tracker.add_combatant(_pc("b", "B", 12))
	var ids := _order_ids()
	_check(ids.size() == 3 and str(ids[1]) == "b", "added combatant inserted by initiative")
	_tracker.remove_combatant("b")
	var ids2 := _order_ids()
	_check(ids2.size() == 2, "removed combatant gone")


func test_undo() -> void:
	_new_tracker()
	_tracker.start_combat([_pc("a", "A", 20)])
	_tracker.apply_damage("a", 4)
	_check(int(_tracker._find_combatant("a")["hp"]["current"]) == 6, "damage applied (10 -> 6)")
	var ok: bool = _tracker.undo()
	_check(ok, "undo returns true with history")
	_check(int(_tracker._find_combatant("a")["hp"]["current"]) == 10, "undo restores HP")
	_new_tracker()
	_check(not _tracker.undo(), "undo on empty stack returns false")