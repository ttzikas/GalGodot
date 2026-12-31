extends SceneTree
## Headless verification for ScenarioRegistry + its integration with
## DungeonMapGenerator, MapState v1.0.0 and the real ASSET_LIST audio slots.
## Run from godot/:
##   godot --headless --path . -s res://tests/test_scenario_registry.gd

const Reg := preload("res://scripts/map/scenario_registry.gd")
const Gen := preload("res://scripts/map/dungeon_map_generator.gd")
const LanProj := preload("res://scripts/net/lan_projection.gd")

var _passed := 0
var _failed := 0


func _initialize() -> void:
	print("== ScenarioRegistry tests ==")
	test_self_validation()
	test_ids_and_aliases()
	test_lookup_semantics()
	test_asset_manifest_crosscheck()
	test_schema_coverage()
	test_generator_config()
	test_secrecy()
	test_deterministic_seeds()
	test_build_map_all_themes()
	test_loot_and_npc_wiring()
	print("\nScenarioRegistry tests complete: %d passed, %d failed" % [_passed, _failed])
	quit(1 if _failed > 0 else 0)


func _check(cond: bool, label: String) -> void:
	if cond:
		_passed += 1
		print("  PASS  " + label)
	else:
		_failed += 1
		push_error("  FAIL  " + label)


func _manifest_audio_ids(section_key: String) -> Array:
	var out: Array = []
	var f := FileAccess.open("res://assets/asset_manifest.json", FileAccess.READ)
	if f == null:
		return out
	var parsed = JSON.parse_string(f.get_as_text())
	f.close()
	if not (parsed is Dictionary):
		return out
	var section: Dictionary = (parsed as Dictionary).get(section_key, {})
	for item in section.get("items", []):
		if item is Dictionary:
			var d: Dictionary = item
			if d.has("name"):
				out.append(str(d["name"]).get_file().get_basename())
			elif d.has("res"):
				out.append(str(d["res"]).get_file().get_basename())
	return out


func test_self_validation() -> void:
	var problems := Reg.validate()
	if not problems.is_empty():
		for p in problems:
			print("    problem: " + p)
	_check(problems.is_empty(), "validate() reports zero problems (ids/audio/levels/dims/lighting)")


func test_ids_and_aliases() -> void:
	var ids := Reg.list_ids()
	_check(ids.size() == 14, "14 themes registered (12 schema templates + sewers + mountain_pass)")
	var sorted_ok := true
	var uniq := {}
	for i in range(ids.size()):
		uniq[ids[i]] = true
		if i > 0 and ids[i - 1] > ids[i]:
			sorted_ok = false
	_check(sorted_ok and uniq.size() == ids.size(), "list_ids() sorted and unique")
	_check(Reg.resolve_id("castle") == "castle_keep", "alias castle -> castle_keep")
	_check(Reg.resolve_id("arcane_sanctum") == "wizard_tower", "alias arcane_sanctum -> wizard_tower")
	_check(Reg.resolve_id("  CASTLE  ") == "castle_keep", "ids normalized (trim + lowercase)")
	_check(Reg.has_scenario("crypt") and Reg.has_scenario("ship_deck"),
		"crypt and ship_deck themes exist (schema templates were unreachable before)")


func test_lookup_semantics() -> void:
	_check(Reg.resolve_id("no_such_theme") == "", "unknown id resolves to empty (typo detection)")
	_check(Reg.get_scenario_strict("no_such_theme").is_empty(), "strict lookup returns {} for unknown")
	_check(str(Reg.get_scenario("no_such_theme").get("id", "")) == "dungeon",
		"lenient lookup falls back to dungeon")
	var a := Reg.get_scenario("forest")
	a["title"] = "MUTATED"
	(a["generator"] as Dictionary)["width_squares"] = 999
	var b := Reg.get_scenario("forest")
	_check(str(b["title"]) == "Whispering Timberland" and int(b["generator"]["width_squares"]) == 35,
		"get_scenario returns a deep copy (const table cannot be mutated)")
	var lr: Dictionary = Reg.get_scenario("dragon_lair")["level_range"]
	_check(int(lr["min"]) == 10 and int(lr["max"]) == 18, "level_range is {min,max} ints, not a string")


func test_asset_manifest_crosscheck() -> void:
	var amb := _manifest_audio_ids("ambience_section")
	var sfx := _manifest_audio_ids("sfx_section")
	_check(amb.size() >= 5, "asset_manifest ambience section readable (%d entries)" % amb.size())
	var amb_ok := true
	var sfx_ok := true
	for id in Reg.list_ids():
		var s := Reg.get_scenario(id)
		if not (str(s["ambience_id"]) in amb):
			amb_ok = false
			print("    missing ambience: " + str(s["ambience_id"]))
		for cue in s["default_sfx"]:
			if not (str(cue) in sfx):
				sfx_ok = false
				print("    missing sfx: " + str(cue))
	_check(amb_ok, "every ambience_id exists in asset_manifest.json (no phantom loops)")
	_check(sfx_ok, "every default_sfx cue exists in asset_manifest.json (sfx_rubble_shift fixed)")
	_check(Reg.AMBIENCE_IDS.size() == 5 and Reg.SFX_IDS.size() == 22,
		"registry audio constants match ASSET_LIST counts (5 ambience / 22 sfx)")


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
	_check(int(cfg["seed"]) == 4242, "explicit seed honoured")
	_check(str(cfg["scenario_id"]) == "tavern" and str(cfg["map_name"]) == "The Oxblood Flagon",
		"config carries scenario id + public map name")
	_check(str(cfg["scenario_template_id"]) == "tavern", "config carries schema template for to_map_state")
	_check(int(cfg["level_min"]) == 1 and int(cfg["level_max"]) == 5, "level range forwarded")
	_check(cfg.has("ambient_darkness") and cfg.has("ambient_tint_hex") and cfg.has("firelight_glow"),
		"lighting preset forwarded (MapState requires it)")
	var no_seed := Reg.build_generator_config("tavern")
	_check(not no_seed.has("seed"), "seed omitted when 0 (generator picks a time-based seed)")
	var leaked: Array[String] = []
	var gm_keys: Array[String] = ["hooks", "encounters", "npcs", "loot_table", "description"]
	for k in gm_keys:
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
	var built := Reg.build_map("dragon_lair", 777)
	var projected := LanProj.project_map_for_players(built["runtime"])
	var txt := JSON.stringify(projected)
	_check(txt.find("loot_hoard_platinum") == -1 and txt.find("Adult Red Dragon") == -1,
		"player projection contains neither loot ids nor encounter names")
	_check(txt.find("procedural_seed") == -1 and txt.find("\"stats\"") == -1,
		"player projection carries no seed/stats block")


func test_deterministic_seeds() -> void:
	var a := Reg.derive_seed("city", 90210, 0)
	var b := Reg.derive_seed("city", 90210, 0)
	_check(a == b and a > 0, "derive_seed is stable and positive")
	_check(Reg.derive_seed("city", 90210, 1) != a, "slot index changes the seed")
	_check(Reg.derive_seed("cave", 90210, 0) != a, "theme changes the seed")
	_check(Reg.derive_seed("city", 90211, 0) != a, "session seed changes the seed")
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


func test_build_map_all_themes() -> void:
	var required := ["map_id", "schema_version", "scenario_template_id", "public_title", "gm_title",
		"level_range", "hook_public", "dm_hook_notes", "ambience", "lighting", "grid",
		"generator", "terrain_layers", "dm_notes", "updated_at"]
	var all_ok := true
	var templates_ok := true
	var lighting_ok := true
	for id in Reg.list_ids():
		var built := Reg.build_map(id, Reg.derive_seed(id, 5150, 0))
		var ms: Dictionary = built["map_state"]
		for k in required:
			if not ms.has(k):
				all_ok = false
				print("    " + id + " missing MapState key " + k)
		if str(ms["scenario_template_id"]) != Reg.schema_template_for(id):
			templates_ok = false
			print("    " + id + " template drift: " + str(ms["scenario_template_id"]))
		if ms.has("entities") or ms.has("stats"):
			all_ok = false
		var light: Dictionary = ms["lighting"]
		if not (light.has("ambient_darkness") and light.has("ambient_tint_hex") and light.has("firelight_glow")):
			lighting_ok = false
	_check(all_ok, "all 14 themes produce a complete MapState v1.0.0 (no entities/stats)")
	_check(templates_ok, "MapState scenario_template_id matches the registry mapping for every theme")
	_check(lighting_ok, "every MapState carries the schema-required lighting block")
	var keep := Reg.build_map("castle", 31337)
	_check(str(keep["map_state"]["scenario_template_id"]) == "castle_keep",
		"legacy id 'castle' still yields a schema-valid castle_keep MapState")
	var mp := Reg.build_map("mountain_pass", 31337)
	_check(str(mp["map_state"]["scenario_template_id"]) == "cave",
		"mountain_pass no longer silently degrades to the dungeon template")


func test_loot_and_npc_wiring() -> void:
	var built := Reg.build_map("forest", 2024)
	var runtime: Dictionary = built["runtime"]
	var table: Array = Reg.get_scenario("forest")["loot_table"]
	var chests := 0
	var wired := true
	for e in runtime["entities"]:
		if e is Dictionary and str(e["kind"]) == "loot":
			chests += 1
			if JSON.stringify(e["gm_only"]["assigned_loot_ids"]) != JSON.stringify(table):
				wired = false
	_check(chests > 0 and wired, "apply_loot_tables rewrote every chest with the theme loot table")
	_check(JSON.stringify(runtime["entities"]).find("loot_coins_gp") == -1,
		"generator placeholder loot ids replaced")
	var seeds := Reg.npc_entity_seeds("forest")
	_check(seeds.size() == 1 and str(seeds[0]["id"]) == "forest_npc_ranger_scout",
		"npc seeds are theme-prefixed (no id collisions across preloaded maps)")
	_check(str(seeds[0]["visibility"]) == "hidden" and str(seeds[0]["kind"]) == "npc",
		"npc seeds start hidden for GM reveal")
	_check(FileAccess.file_exists("res://assets/images/tokens/mini_fighter_painted.png"),
		"npc figurine points at a real on-disk token (house asset rule)")
	_check(not seeds[0].has("position"), "npc seeds are placement templates (MapCanvas sets position)")
