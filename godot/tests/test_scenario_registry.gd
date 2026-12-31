extends SceneTree
## Headless verification for ScenarioRegistry (scripts/map/scenario_registry.gd).
## Run from godot/:
##   godot --headless --path . -s res://tests/test_scenario_registry.gd

const Reg := preload("res://scripts/map/scenario_registry.gd")

var _passed := 0
var _failed := 0


func _initialize() -> void:
	print("== ScenarioRegistry tests ==")
	test_all_scenarios_valid()
	test_schema_coverage()
	test_generator_config()
	test_secrecy()
	test_deterministic_seeds()
	test_preload_set()
	print("\nScenarioRegistry tests complete: %d passed, %d failed" % [_passed, _failed])
	quit(1 if _failed > 0 else 0)


func _check(cond: bool, label: String) -> void:
	if cond:
		_passed += 1
		print("  PASS  " + label)
	else:
		_failed += 1
		push_error("  FAIL  " + label)


func test_all_scenarios_valid() -> void:
	var problems := Reg.validate()
	if not problems.is_empty():
		for p in problems:
			push_error("    " + p)
	_check(problems.is_empty(), "validate() reports zero problems (31 checks: audio, schema, dims, lighting)")
	_check(Reg.list_ids().size() == 14, "14 scenarios registered (12 schema templates + sewers + mountain_pass)")


func test_schema_coverage() -> void:
	var covered := {}
	for id in Reg.list_ids():
		covered[Reg.schema_template_for(id)] = true
	var missing: Array[String] = []
	for t in Reg.SCHEMA_TEMPLATES:
		if not covered.has(t):
			missing.append(t)
	_check(missing.is_empty(), "all 12 map_state scenario_template_id values reachable")
	_check(Reg.schema_template_for("castle") == "castle_keep", "castle maps to schema castle_keep")
	_check(Reg.schema_template_for("arcane_sanctum") == "wizard_tower", "sanctum maps to wizard_tower")
	_check(Reg.schema_template_for("sewers") == "dungeon", "sewers reuses the dungeon map template")
	_check(Reg.schema_template_for("mountain_pass") == "cave", "mountain_pass reuses the cave map template")


func test_generator_config() -> void:
	var cfg := Reg.build_generator_config("tavern", 4242)
	_check(int(cfg["seed"]) == 4242, "explicit seed honored")
	_check(str(cfg["scenario_id"]) == "tavern" and str(cfg["map_name"]) == "The Oxblood Flagon",
		"config carries scenario id + public map name")
	_check(str(cfg["scenario_template_id"]) == "tavern", "config carries schema template for to_map_state")
	_check(int(cfg["level_min"]) == 1 and int(cfg["level_max"]) == 5, "level range forwarded")
	_check(cfg.has("ambient_darkness") and cfg.has("ambient_tint_hex") and cfg.has("firelight_glow"),
		"lighting preset forwarded (MapState requires it)")
	var no_seed := Reg.build_generator_config("tavern")
	_check(not no_seed.has("seed"), "seed omitted when 0 (generator picks a time-based seed)")
	var leaked: Array[String] = []
	for k in ["hooks", "encounters", "npcs", "loot_table", "description"]:
		if cfg.has(k):
			leaked.append(k)
	_check(leaked.is_empty(), "generator config carries no GM-only scenario content")


func test_secrecy() -> void:
	var brief := Reg.public_brief("dragon_lair")
	var banned := ["hooks", "encounters", "npcs", "loot_table", "gm_only", "default_sfx", "generator"]
	var leaks: Array[String] = []
	for k in banned:
		if brief.has(k):
			leaks.append(k)
	_check(leaks.is_empty(), "public_brief exposes no GM-only keys")
	_check(str(brief["hook_public"]) != "" and brief.has("title"), "public_brief has a usable public hook")


func test_deterministic_seeds() -> void:
	var a := Reg.derive_seed("city", 90210, 0)
	var b := Reg.derive_seed("city", 90210, 0)
	_check(a == b and a > 0, "derive_seed is stable and positive")
	_check(Reg.derive_seed("city", 90210, 1) != a, "slot index changes the seed")
	_check(Reg.derive_seed("cave", 90210, 0) != a, "theme changes the seed")
	_check(Reg.derive_seed("city", 90211, 0) != a, "session seed changes the seed")


func test_preload_set() -> void:
	var set_a := Reg.build_preload_set(["tavern", "city", "dungeon"], 90210)
	var set_b := Reg.build_preload_set(["tavern", "city", "dungeon"], 90210)
	_check(JSON.stringify(set_a) == JSON.stringify(set_b), "preload set is byte-identical across calls")
	var seeds := {}
	var all_seeded := true
	for cfg in set_a:
		if not cfg.has("seed"):
			all_seeded = false
		seeds[int(cfg["seed"])] = true
	_check(all_seeded and seeds.size() == 3, "preload set: 3 distinct explicit seeds (reproducible maps)")