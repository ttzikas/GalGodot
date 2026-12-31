class_name CombatTracker
extends RefCounted
## D&D 5e (2024) combat state controller for TableChronicle (Godot 4).
## Manages initiative order, per-turn action/bonus/reaction/movement economy,
## damage/healing/temp HP, death saves, defeat XP awards, and Ctrl+Z style undo.

signal combat_state_changed(state: Dictionary)
signal combat_event_logged(channel: String, audience: String, text: String)

var state: Dictionary = {
	"active": false,
	"round": 0,
	"turn_index": 0,
	"combatants": [], # Array[Dictionary]
	"xp_pool": 0,
	"xp_awarded_total": 0,
	"undo_stack": [] # Array[Dictionary] snapshots
}


func start_combat(combatants_input: Array, xp_pool: int = 0) -> Dictionary:
	_push_undo("start_combat")
	var ordered: Array[Dictionary] = []
	for raw in combatants_input:
		if not (raw is Dictionary):
			continue
		var entry := _normalize_combatant(raw)
		ordered.append(entry)

	ordered.sort_custom(_by_initiative)

	state["active"] = true
	state["round"] = 1
	state["turn_index"] = 0
	state["combatants"] = ordered
	state["xp_pool"] = maxi(0, xp_pool)
	state["xp_awarded_total"] = 0

	if not ordered.is_empty():
		_reset_economy_for_combatant(ordered[0])

	_emit_log("combat", "all", "Combat began - Round 1. %s goes first." % _active_name())
	combat_state_changed.emit(state.duplicate(true))
	return state.duplicate(true)


func end_combat() -> Dictionary:
	_push_undo("end_combat")
	state["active"] = false
	_emit_log("combat", "all", "Combat ended. Total XP awarded: %d." % int(state.get("xp_awarded_total", 0)))
	combat_state_changed.emit(state.duplicate(true))
	return state.duplicate(true)


func next_turn() -> Dictionary:
	var list: Array = state.get("combatants", [])
	if not bool(state.get("active", false)) or list.is_empty():
		return state.duplicate(true)

	_push_undo("next_turn")
	var idx := int(state.get("turn_index", 0))
	var attempts := 0
	var found := false
	while attempts < list.size():
		idx += 1
		if idx >= list.size():
			idx = 0
			state["round"] = int(state.get("round", 1)) + 1
		var candidate: Dictionary = list[idx]
		var out_of_action := bool(candidate.get("defeated", false)) \
			or str(candidate.get("status", "active")) == "dead"
		if not out_of_action:
			found = true
			break
		attempts += 1

	if not found:
		state["active"] = false
		_emit_log("combat", "all", "No combatants remain able to act. Combat ends.")
		combat_state_changed.emit(state.duplicate(true))
		return state.duplicate(true)

	state["turn_index"] = idx
	var active: Dictionary = list[idx]
	_reset_economy_for_combatant(active)
	_emit_log("combat", "all", "Round %d - %s's turn." % [int(state.get("round", 1)), str(active.get("name", "Combatant"))])
	combat_state_changed.emit(state.duplicate(true))
	return state.duplicate(true)


func spend_economy(combatant_id: String, resource: String, amount_ft: int = 5) -> Dictionary:
	var c := _find_combatant(combatant_id)
	if c.is_empty():
		return {"ok": false, "reason": "Combatant not found."}

	var econ: Dictionary = c.get("economy", {})
	match resource:
		"action":
			if not bool(econ.get("action_available", true)):
				return {"ok": false, "reason": "Action already spent."}
			_push_undo("spend_action")
			econ["action_available"] = false
		"bonus_action":
			if not bool(econ.get("bonus_action_available", true)):
				return {"ok": false, "reason": "Bonus action already spent."}
			_push_undo("spend_bonus_action")
			econ["bonus_action_available"] = false
		"reaction":
			if not bool(econ.get("reaction_available", true)):
				return {"ok": false, "reason": "Reaction already spent."}
			_push_undo("spend_reaction")
			econ["reaction_available"] = false
		"movement":
			var remaining := int(econ.get("movement_remaining_ft", 0))
			var cost := maxi(0, amount_ft)
			if cost > remaining:
				return {"ok": false, "reason": "Not enough movement (%d ft left)." % remaining}
			_push_undo("spend_movement")
			econ["movement_remaining_ft"] = remaining - cost
		_:
			return {"ok": false, "reason": "Unknown economy resource."}

	c["economy"] = econ
	combat_state_changed.emit(state.duplicate(true))
	return {"ok": true, "economy": econ.duplicate(true)}


func apply_damage(combatant_id: String, amount: int, is_critical_death_fail: bool = false, hidden_from_players: bool = false) -> Dictionary:
	var c := _find_combatant(combatant_id)
	if c.is_empty():
		return {"ok": false, "reason": "Combatant not found."}

	_push_undo("apply_damage")
	var dmg := maxi(0, amount)
	var hp: Dictionary = c.get("hp", {"current": 0, "max": 1, "temp": 0})
	var temp := int(hp.get("temp", 0))
	var cur := int(hp.get("current", 0))
	var was_down := cur <= 0

	if temp > 0:
		var absorbed := mini(temp, dmg)
		temp -= absorbed
		dmg -= absorbed

	cur = maxi(0, cur - dmg)
	hp["temp"] = temp
	hp["current"] = cur
	c["hp"] = hp

	var audience := "gm_only" if hidden_from_players else "all"
	var cname := str(c.get("name", "Combatant"))

	if cur == 0:
		if str(c.get("kind", "creature")) == "player":
			var ds: Dictionary = c.get("death_saves", {"successes": 0, "failures": 0})
			if was_down:
				ds["failures"] = mini(3, int(ds.get("failures", 0)) + (2 if is_critical_death_fail else 1))
				c["death_saves"] = ds
				if int(ds["failures"]) >= 3:
					c["status"] = "dead"
					_emit_log("combat", audience, "%s has died (3 death save failures)." % cname)
				else:
					_emit_log("combat", audience, "%s took damage while down (death save failures: %d/3)." % [cname, int(ds["failures"])])
			else:
				c["status"] = "unconscious"
				_emit_log("combat", audience, "%s drops to 0 HP and is unconscious!" % cname)
		else:
			var xp_awarded := _mark_creature_defeated(c)
			_emit_log("combat", audience, "%s is defeated! (+%d XP)" % [cname, xp_awarded])
	else:
		_emit_log("combat", audience, "%s takes %d damage (%d/%d HP)." % [cname, amount, cur, int(hp.get("max", cur))])

	combat_state_changed.emit(state.duplicate(true))
	return {"ok": true, "combatant": c.duplicate(true)}


func apply_healing(combatant_id: String, amount: int) -> Dictionary:
	var c := _find_combatant(combatant_id)
	if c.is_empty():
		return {"ok": false, "reason": "Combatant not found."}

	_push_undo("apply_healing")
	var heal := maxi(0, amount)
	var hp: Dictionary = c.get("hp", {"current": 0, "max": 1, "temp": 0})
	var max_hp := int(hp.get("max", 1))
	var cur := int(hp.get("current", 0))

	cur = mini(max_hp, cur + heal)
	hp["current"] = cur
	c["hp"] = hp

	var status := str(c.get("status", ""))
	if cur > 0 and (status == "unconscious" or status == "stable"):
		c["status"] = "active"
		c["death_saves"] = {"successes": 0, "failures": 0}

	_emit_log("combat", "all", "%s heals %d HP (%d/%d HP)." % [str(c.get("name", "Combatant")), heal, cur, max_hp])
	combat_state_changed.emit(state.duplicate(true))
	return {"ok": true, "combatant": c.duplicate(true)}


func record_death_save(combatant_id: String, success: bool, nat_20: bool = false) -> Dictionary:
	var c := _find_combatant(combatant_id)
	if c.is_empty():
		return {"ok": false, "reason": "Combatant not found."}

	_push_undo("death_save")
	var ds: Dictionary = c.get("death_saves", {"successes": 0, "failures": 0})
	var cname := str(c.get("name", "Combatant"))

	if nat_20:
		var hp: Dictionary = c.get("hp", {"current": 0, "max": 1, "temp": 0})
		hp["current"] = 1
		c["hp"] = hp
		c["status"] = "active"
		c["death_saves"] = {"successes": 0, "failures": 0}
		_emit_log("combat", "all", "%s rolled a Natural 20 on a death save and regains 1 HP!" % cname)
	elif success:
		ds["successes"] = mini(3, int(ds.get("successes", 0)) + 1)
		c["death_saves"] = ds
		if int(ds["successes"]) >= 3:
			c["status"] = "stable"
			_emit_log("combat", "all", "%s is stabilized (3 death save successes)." % cname)
		else:
			_emit_log("combat", "all", "%s succeeded a death save (%d/3)." % [cname, int(ds["successes"])])
	else:
		ds["failures"] = mini(3, int(ds.get("failures", 0)) + 1)
		c["death_saves"] = ds
		if int(ds["failures"]) >= 3:
			c["status"] = "dead"
			_emit_log("combat", "all", "%s failed their 3rd death save." % cname)
		else:
			_emit_log("combat", "all", "%s failed a death save (%d/3)." % [cname, int(ds["failures"])])

	combat_state_changed.emit(state.duplicate(true))
	return {"ok": true, "combatant": c.duplicate(true)}


func award_party_xp(party_character_ids: Array) -> Dictionary:
	if party_character_ids.is_empty():
		return {"per_member": 0, "total": 0}
	var total := int(state.get("xp_pool", 0))
	var share := int(floor(float(total) / float(party_character_ids.size())))
	var shares := {}
	for cid in party_character_ids:
		shares[str(cid)] = share
	state["xp_awarded_total"] = int(state.get("xp_awarded_total", 0)) + total
	state["xp_pool"] = 0
	_emit_log("combat", "all", "Awarded %d XP (%d XP per party member)." % [total, share])
	combat_state_changed.emit(state.duplicate(true))
	return {"per_member": share, "total": total, "shares": shares}


func add_combatant(combatant: Dictionary) -> Dictionary:
	if not bool(state.get("active", false)):
		return {"ok": false, "reason": "Combat is not active."}
	var entry := _normalize_combatant(combatant)
	_push_undo("add_combatant")
	var list: Array[Dictionary] = []
	for c in state.get("combatants", []):
		if c is Dictionary:
			list.append(c)
	list.append(entry)
	list.sort_custom(_by_initiative)
	state["combatants"] = list
	_emit_log("combat", "all", "%s joins the battle." % str(entry.get("name", "Combatant")))
	combat_state_changed.emit(state.duplicate(true))
	return {"ok": true}


func remove_combatant(combatant_id: String) -> Dictionary:
	var list: Array = state.get("combatants", [])
	var idx := _index_of(combatant_id)
	if idx < 0:
		return {"ok": false, "reason": "Combatant not found."}
	_push_undo("remove_combatant")
	list.remove_at(idx)
	if int(state.get("turn_index", 0)) >= list.size() and not list.is_empty():
		state["turn_index"] = 0
	combat_state_changed.emit(state.duplicate(true))
	return {"ok": true}


func undo() -> bool:
	var stack: Array = state.get("undo_stack", [])
	if stack.is_empty():
		return false
	var snapshot: Dictionary = stack.pop_back()
	var restored_stack := stack
	state = snapshot.get("snapshot", {}).duplicate(true)
	state["undo_stack"] = restored_stack
	_emit_log("combat", "gm_only", "Undid last combat action (%s)." % str(snapshot.get("label", "action")))
	combat_state_changed.emit(state.duplicate(true))
	return true


## Initiative comparator: higher initiative first, ties by dex_mod, then name.
func _by_initiative(a: Dictionary, b: Dictionary) -> bool:
	var ia := int(a.get("initiative", 0))
	var ib := int(b.get("initiative", 0))
	if ia != ib:
		return ia > ib
	var da := int(a.get("dex_mod", 0))
	var db := int(b.get("dex_mod", 0))
	if da != db:
		return da > db
	return str(a.get("name", "")) < str(b.get("name", ""))


func _mark_creature_defeated(c: Dictionary) -> int:
	if bool(c.get("defeated", false)):
		return 0
	c["defeated"] = true
	c["status"] = "defeated"
	var xp := maxi(0, int(c.get("xp_value", 0)))
	state["xp_pool"] = int(state.get("xp_pool", 0)) + xp
	return xp


func _reset_economy_for_combatant(c: Dictionary) -> void:
	var speed := maxi(0, int(c.get("speed_ft", 30)))
	c["economy"] = {
		"action_available": true,
		"bonus_action_available": true,
		"reaction_available": true,
		"movement_remaining_ft": speed
	}


func _normalize_combatant(raw: Dictionary) -> Dictionary:
	var c := raw.duplicate(true)
	var speed := maxi(0, int(c.get("speed_ft", 30)))
	if not c.has("hp"):
		c["hp"] = {"current": 10, "max": 10, "temp": 0}
	if not c.has("death_saves"):
		c["death_saves"] = {"successes": 0, "failures": 0}
	if not c.has("status"):
		c["status"] = "active"
	if not c.has("defeated"):
		c["defeated"] = false
	if not c.has("economy"):
		c["economy"] = {
			"action_available": true,
			"bonus_action_available": true,
			"reaction_available": true,
			"movement_remaining_ft": speed
		}
	return c


func _find_combatant(combatant_id: String) -> Dictionary:
	for c in state.get("combatants", []):
		if c is Dictionary and str(c.get("id", "")) == combatant_id:
			return c
	return {}


func _index_of(combatant_id: String) -> int:
	var list: Array = state.get("combatants", [])
	for i in range(list.size()):
		if list[i] is Dictionary and str((list[i] as Dictionary).get("id", "")) == combatant_id:
			return i
	return -1


func _active_name() -> String:
	var list: Array = state.get("combatants", [])
	var idx := int(state.get("turn_index", 0))
	if idx >= 0 and idx < list.size() and list[idx] is Dictionary:
		return str(list[idx].get("name", "Combatant"))
	return "Nobody"


func _push_undo(label: String) -> void:
	var stack: Array = state.get("undo_stack", [])
	var snap := state.duplicate(true)
	snap.erase("undo_stack")
	stack.append({"label": label, "snapshot": snap})
	if stack.size() > 50:
		stack.pop_front()
	state["undo_stack"] = stack


func _emit_log(channel: String, audience: String, text: String) -> void:
	combat_event_logged.emit(channel, audience, text)