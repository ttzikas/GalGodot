extends SceneTree
## Unit tests for CharacterValidator (D&D 5e 2024 rules).
## Works as a headless SceneTree script (CLI/CI, no third-party runner) and stays
## GUT-friendly (drop into addons/gut and rename test_* methods if you adopt GUT).
##
## Run headless:
##   godot --headless --path . -s res://tests/test_character_validator.gd
## (or: godot --headless --script res://tests/test_character_validator.gd from project root)

const CharacterValidatorScript := preload("res://scripts/rules/character_validator.gd")
const RulesMetaScript := preload("res://scripts/rules/rules_meta_2024.gd")
const LanProj := preload("res://scripts/net/lan_projection.gd")

var _passed := 0
var _failed := 0


func _initialize() -> void:
    test_point_buy_valid_and_over_budget()
    test_point_buy_out_of_range()
    test_standard_array_validation()
    test_background_asi_2024_rules()
    test_two_handed_weapon_conflicts()
    test_dual_wield_and_shield_proficiency()
    test_inventory_first_gate()
    test_homebrew_override_and_acknowledgments()
    test_bram_baseline_and_skill_caps()
    test_expertise_grants_by_class()
    test_feat_tier_level_gates()
    test_non_caster_spell_gates()
    test_wizard_caps_and_spell_level_access()
    test_dual_wielder_feat_and_light_pair()
    test_attunement_cap()
    test_equip_zero_quantity()
    test_rules_meta_allowances()
    test_lan_projection_secrecy_helpers()
    test_character_creator_scene_boots()

    print("\nCharacterValidator tests complete: %d passed, %d failed" % [_passed, _failed])
    quit(1 if _failed > 0 else 0)


func _assert_true(condition: bool, label: String) -> void:
    if condition:
        _passed += 1
        print("[PASS] %s" % label)
    else:
        _failed += 1
        push_error("[FAIL] %s" % label)


func _has_error_code(result: Dictionary, code: String, bucket: String = "errors") -> bool:
    var list: Array = result.get(bucket, [])
    for entry in list:
        if entry is Dictionary and str(entry.get("code", "")) == code:
            return true
    return false


func _base_character() -> Dictionary:
    return {
        "homebrew_enabled": false,
        "homebrew_violations_ack": [],
        "identity": {
            "class_levels": [{"class": "Fighter", "subclass": "Battle Master", "level": 3}],
            "level": 3
        },
        "abilities": {
            "method": "point_buy_27",
            "base_scores": {"str": 15, "dex": 14, "con": 14, "int": 10, "wis": 10, "cha": 8},
            "scores": {"str": 17, "dex": 14, "con": 15, "int": 10, "wis": 10, "cha": 8},
            "background_asi": {
                "allowed_abilities": ["str", "con", "wis"],
                "allocations": {"str": 2, "con": 1}
            }
        },
        "proficiencies": {
            "armor": ["Light", "Medium", "Heavy", "Shields"],
            "skills": {"Athletics": "proficient", "Perception": "proficient"},
            "feats": []
        },
        "spellcasting": {
            "enabled": false,
            "cantrips": [],
            "prepared_spells": [],
            "slots": {}
        },
        "inventory": {
            "items": [],
            "equipped_slots": {}
        }
    }


## Bram Oakshield (Goliath Fighter 3 / Soldier) with full gear — used by extended tests.
func _bram() -> Dictionary:
    var c := _base_character()
    c["identity"]["class_levels"] = [{"class": "Fighter", "subclass": "Battle Master", "level": 3}]
    c["abilities"]["base_scores"] = {"str": 14, "dex": 12, "con": 14, "int": 10, "wis": 13, "cha": 8}
    c["abilities"]["scores"] = {"str": 16, "dex": 12, "con": 15, "int": 10, "wis": 13, "cha": 8}
    c["abilities"]["background_asi"] = {"allowed_abilities": ["str", "dex", "con"], "allocations": {"str": 2, "con": 1}}
    c["proficiencies"]["feats"] = [{"name": "Tavern Brawler", "tier": "origin", "source": "background:Soldier"}]
    c["inventory"]["items"] = [
        {"instance_id": "itm_sword", "base_item_id": "longsword", "custom_name": "Sun-Etched Longsword",
         "quantity": 1, "category": "weapon_versatile", "equipped": true, "properties": ["versatile"],
         "requires_attunement": false, "attuned": false},
        {"instance_id": "itm_great", "base_item_id": "greatsword", "custom_name": "Greatsword",
         "quantity": 1, "category": "weapon_two_handed", "equipped": false, "properties": ["two_handed", "heavy"],
         "requires_attunement": false, "attuned": false},
        {"instance_id": "itm_shield", "base_item_id": "shield", "custom_name": "Kite Shield",
         "quantity": 1, "category": "shield", "equipped": false, "properties": [],
         "requires_attunement": false, "attuned": false},
        {"instance_id": "itm_chain", "base_item_id": "chainmail", "custom_name": "Chain Mail",
         "quantity": 1, "category": "heavy_armor", "equipped": true, "properties": [],
         "requires_attunement": false, "attuned": false},
        {"instance_id": "itm_dagger", "base_item_id": "dagger", "custom_name": "Dagger",
         "quantity": 2, "category": "weapon_light", "equipped": false, "properties": ["light", "finesse"],
         "requires_attunement": false, "attuned": false},
        {"instance_id": "itm_ring", "base_item_id": "ring_of_protection", "custom_name": "Ring of Protection",
         "quantity": 1, "category": "ring", "equipped": false, "properties": [],
         "requires_attunement": true, "attuned": false},
        {"instance_id": "itm_amulet", "base_item_id": "amulet_of_health", "custom_name": "Amulet of Health",
         "quantity": 1, "category": "amulet", "equipped": false, "properties": [],
         "requires_attunement": true, "attuned": false},
        {"instance_id": "itm_wand", "base_item_id": "wand_of_secrets", "custom_name": "Wand of Secrets",
         "quantity": 1, "category": "wand", "equipped": false, "properties": [],
         "requires_attunement": true, "attuned": false}
    ]
    c["inventory"]["equipped_slots"] = {"armor": "itm_chain", "main_hand": "itm_sword"}
    return c


func _meta(char_data: Dictionary) -> Dictionary:
    return RulesMetaScript.build_rules_meta(char_data)


func test_point_buy_valid_and_over_budget() -> void:
    var valid_char := _base_character()
    # Cost: 15(9)+14(7)+14(7)+10(2)+10(2)+8(0) = 27
    var res_ok := CharacterValidatorScript.validate_character(valid_char)
    _assert_true(bool(res_ok["is_valid"]), "Point Buy 27 exact budget passes")

    var over_char := _base_character()
    over_char["abilities"]["base_scores"]["dex"] = 15 # +2 => 29 points
    var res_bad := CharacterValidatorScript.validate_character(over_char)
    _assert_true(not bool(res_bad["is_valid"]), "Point Buy >27 blocks save")
    _assert_true(_has_error_code(res_bad, "ABILITY_POINT_BUY_EXCEEDED"), "Emits ABILITY_POINT_BUY_EXCEEDED")


func test_point_buy_out_of_range() -> void:
    var c := _base_character()
    c["abilities"]["base_scores"]["cha"] = 7
    var res := CharacterValidatorScript.validate_character(c)
    _assert_true(not bool(res["is_valid"]), "Point Buy <8 blocks save")
    _assert_true(_has_error_code(res, "ABILITY_POINT_BUY_RANGE"), "Emits ABILITY_POINT_BUY_RANGE")


func test_standard_array_validation() -> void:
    var c := _base_character()
    c["abilities"]["method"] = "standard_array"
    c["abilities"]["base_scores"] = {"str": 15, "dex": 14, "con": 13, "int": 12, "wis": 10, "cha": 8}
    _assert_true(bool(CharacterValidatorScript.validate_character(c)["is_valid"]), "Standard Array exact set passes")

    c["abilities"]["base_scores"]["cha"] = 10 # duplicate 10, missing 8
    var res := CharacterValidatorScript.validate_character(c)
    _assert_true(_has_error_code(res, "ABILITY_STANDARD_ARRAY_MISMATCH"), "Standard Array duplicate/missing fails")


func test_background_asi_2024_rules() -> void:
    var c := _base_character()
    c["abilities"]["background_asi"]["allocations"] = {"str": 1, "con": 1, "wis": 1}
    _assert_true(bool(CharacterValidatorScript.validate_character(c)["is_valid"]), "2024 Background ASI +1/+1/+1 passes")

    # Disallowed ability outside background's 3 options
    c["abilities"]["background_asi"]["allocations"] = {"str": 2, "dex": 1}
    var res_disallowed := CharacterValidatorScript.validate_character(c)
    _assert_true(_has_error_code(res_disallowed, "BG_ASI_DISALLOWED_ABILITY"), "Rejects ASI on disallowed ability")

    # Wrong total (+2 instead of +3)
    c["abilities"]["background_asi"]["allocations"] = {"str": 2}
    var res_total := CharacterValidatorScript.validate_character(c)
    _assert_true(_has_error_code(res_total, "BG_ASI_INVALID_TOTAL"), "Rejects ASI total != +3")


func test_two_handed_weapon_conflicts() -> void:
    var c := _base_character()
    c["inventory"]["items"] = [
        {"instance_id": "greatsword_1", "custom_name": "Greatsword", "category": "weapon_two_handed", "properties": ["two_handed", "heavy"], "quantity": 1, "equipped": true},
        {"instance_id": "shield_1", "custom_name": "Kite Shield", "category": "shield", "properties": [], "quantity": 1, "equipped": true}
    ]
    c["inventory"]["equipped_slots"] = {
        "main_hand": "greatsword_1",
        "off_hand": "shield_1"
    }

    var res := CharacterValidatorScript.validate_character(c)
    _assert_true(not bool(res["is_valid"]), "Two-handed weapon + shield blocks in standard mode")
    _assert_true(_has_error_code(res, "EQUIP_TWO_HANDED_CONFLICT"), "Emits EQUIP_TWO_HANDED_CONFLICT")
    var msg := ""
    for e in res["errors"]:
        if str(e.get("code", "")) == "EQUIP_TWO_HANDED_CONFLICT":
            msg = str(e.get("message", ""))
    _assert_true(msg.find("Greatsword") >= 0 and msg.find("Kite Shield") >= 0, "Conflict message names Greatsword + Kite Shield (spec text)")


func test_dual_wield_and_shield_proficiency() -> void:
    var c := _base_character()
    c["proficiencies"]["armor"] = ["Light"] # No shields
    c["inventory"]["items"] = [
        {"instance_id": "longsword_1", "custom_name": "Longsword", "category": "weapon_one_handed", "properties": ["versatile"], "quantity": 1, "equipped": true},
        {"instance_id": "shield_1", "custom_name": "Shield", "category": "shield", "properties": [], "quantity": 1, "equipped": true}
    ]
    c["inventory"]["equipped_slots"] = {"main_hand": "longsword_1", "off_hand": "shield_1"}

    var res := CharacterValidatorScript.validate_character(c, {"has_dual_wielder_feat": false})
    _assert_true(bool(res["is_valid"]), "Unproficient shield is warning, not blocking error")
    _assert_true(_has_error_code(res, "SHIELD_NOT_PROFICIENT", "warnings"), "Emits SHIELD_NOT_PROFICIENT warning")


func test_inventory_first_gate() -> void:
    var c := _base_character()
    c["inventory"]["items"] = []
    c["inventory"]["equipped_slots"] = {"main_hand": "missing_blade"}
    var res := CharacterValidatorScript.validate_character(c)
    _assert_true(not bool(res["is_valid"]), "Missing inventory item cannot stay equipped")
    _assert_true(_has_error_code(res, "EQUIP_MISSING_FROM_INVENTORY"), "Emits EQUIP_MISSING_FROM_INVENTORY")


func test_homebrew_override_and_acknowledgments() -> void:
    var c := _base_character()
    c["homebrew_enabled"] = true
    c["inventory"]["items"] = [
        {"instance_id": "greatsword_1", "custom_name": "Greatsword", "category": "weapon_two_handed", "properties": ["two_handed"], "quantity": 1, "equipped": true},
        {"instance_id": "shield_1", "custom_name": "Kite Shield", "category": "shield", "properties": [], "quantity": 1, "equipped": true}
    ]
    c["inventory"]["equipped_slots"] = {"main_hand": "greatsword_1", "off_hand": "shield_1"}

    var res := CharacterValidatorScript.validate_character(c)
    _assert_true(bool(res["is_valid"]), "Homebrew mode allows save after confirmation")
    _assert_true(bool(res["requires_homebrew_confirmation"]), "Flags requires_homebrew_confirmation")
    _assert_true((res["errors"] as Array).is_empty(), "No hard blocking errors when Homebrew is enabled")
    _assert_true(_has_error_code(res, "EQUIP_TWO_HANDED_CONFLICT", "homebrew_overrides"), "Conflict surfaces in homebrew_overrides")

    var acks := CharacterValidatorScript.build_homebrew_ack_records(
        res["homebrew_overrides"],
        "2026-12-29T21:32:00Z"
    )
    _assert_true(acks.size() == 1, "Builds 1 acknowledgment record")
    _assert_true(str(acks[0]["code"]) == "EQUIP_TWO_HANDED_CONFLICT", "Preserves override code in ack record")
    _assert_true(str(acks[0]["acknowledged_at"]) == "2026-12-29T21:32:00Z", "Preserves timestamp in ack record")


# --- Extended suite (rules_meta-driven caps, spellcasting, attunement, projection) ---

func test_bram_baseline_and_skill_caps() -> void:
    var bram := _bram()
    var base := CharacterValidatorScript.validate_character(bram, _meta(bram))
    _assert_true(bool(base["is_valid"]) and (base["errors"] as Array).is_empty(), "Bram Oakshield full sheet validates with 0 errors")

    var c := _bram()
    c["proficiencies"]["skills"] = {"Athletics": "proficient", "Perception": "proficient", "Acrobatics": "proficient",
                                     "Insight": "proficient", "Stealth": "proficient", "Survival": "proficient"}
    var res := CharacterValidatorScript.validate_character(c, _meta(c))
    _assert_true(_has_error_code(res, "SKILL_PROF_CAP_EXCEEDED"), "6 skill proficiencies exceed Fighter+Soldier allowance (4)")


func test_expertise_grants_by_class() -> void:
    var c := _bram()
    c["proficiencies"]["skills"] = {"Athletics": "expertise", "Perception": "proficient"}
    var res := CharacterValidatorScript.validate_character(c, _meta(c))
    _assert_true(_has_error_code(res, "EXPERTISE_CAP_EXCEEDED"), "Expertise on Fighter (0 granted) rejected")

    c = _bram()
    c["identity"]["class_levels"] = [{"class": "Rogue", "subclass": null, "level": 1}]
    c["proficiencies"]["skills"] = {"Athletics": "expertise", "Perception": "expertise", "Stealth": "proficient", "Insight": "proficient"}
    res = CharacterValidatorScript.validate_character(c, _meta(c))
    _assert_true(not _has_error_code(res, "EXPERTISE_CAP_EXCEEDED"), "Rogue L1: exactly 2 Expertise accepted")
    c["proficiencies"]["skills"]["Deception"] = "expertise"
    res = CharacterValidatorScript.validate_character(c, _meta(c))
    _assert_true(_has_error_code(res, "EXPERTISE_CAP_EXCEEDED"), "Rogue L1: 3rd Expertise rejected")


func test_feat_tier_level_gates() -> void:
    var c := _bram()
    c["proficiencies"]["feats"].append({"name": "Great Weapon Master", "tier": "general"})
    var res := CharacterValidatorScript.validate_character(c, _meta(c))
    _assert_true(_has_error_code(res, "FEAT_GENERAL_LEVEL"), "General feat at level 3 rejected (needs 4+)")
    c["identity"]["class_levels"][0]["level"] = 4
    res = CharacterValidatorScript.validate_character(c, _meta(c))
    _assert_true(not _has_error_code(res, "FEAT_GENERAL_LEVEL"), "General feat at level 4 accepted")
    c["proficiencies"]["feats"].append({"name": "Boon of Combat Prowess", "tier": "epic_boon"})
    res = CharacterValidatorScript.validate_character(c, _meta(c))
    _assert_true(_has_error_code(res, "FEAT_EPIC_BOON_LEVEL"), "Epic Boon at level 4 rejected (needs 19+)")


func test_non_caster_spell_gates() -> void:
    var c := _bram()
    c["spellcasting"]["cantrips"] = [{"id": "x", "name": "Fire Bolt", "level": 0, "source": "class"}]
    var res := CharacterValidatorScript.validate_character(c, _meta(c))
    _assert_true(_has_error_code(res, "SPELLCASTING_NOT_ENABLED"), "Fighter with class cantrip rejected (no spellcasting)")
    c["spellcasting"]["cantrips"] = [{"id": "x", "name": "Fire Bolt", "level": 0, "source": "feat:magic_initiate"}]
    res = CharacterValidatorScript.validate_character(c, _meta(c))
    _assert_true(not _has_error_code(res, "SPELLCASTING_NOT_ENABLED"), "feat:magic_initiate cantrip exempt from non-caster gate")


func test_wizard_caps_and_spell_level_access() -> void:
    var c := _bram()
    c["identity"]["class_levels"] = [{"class": "Wizard", "subclass": null, "level": 1}]
    c["abilities"]["scores"]["int"] = 16
    c["spellcasting"]["enabled"] = true
    var wm := _meta(c)
    _assert_true(int(wm["cantrip_cap"]) == 5 and int(wm["prepared_spell_cap"]) == 4 and int(wm["max_spell_level_allowed"]) == 1,
        "RulesMeta Wizard L1 (INT 16): cantrip cap 5, prepared cap 4, max spell level 1")
    c["spellcasting"]["cantrips"] = []
    for i in range(6):
        c["spellcasting"]["cantrips"].append({"id": "ct%d" % i, "name": "Cantrip", "level": 0, "source": "class"})
    var res := CharacterValidatorScript.validate_character(c, wm)
    _assert_true(_has_error_code(res, "CANTRIP_CAP_EXCEEDED"), "6 class cantrips exceed Wizard L1 cap (5)")
    c["spellcasting"]["cantrips"] = []
    c["spellcasting"]["prepared_spells"] = []
    for i in range(5):
        c["spellcasting"]["prepared_spells"].append({"id": "sp%d" % i, "name": "Spell", "level": 1, "source": "class"})
    res = CharacterValidatorScript.validate_character(c, wm)
    _assert_true(_has_error_code(res, "PREPARED_SPELL_CAP_EXCEEDED"), "5 prepared spells exceed Wizard L1 cap (INT+level = 4)")
    c["spellcasting"]["prepared_spells"] = [{"id": "sp1", "name": "Scorching Ray", "level": 2, "source": "class"}]
    res = CharacterValidatorScript.validate_character(c, wm)
    _assert_true(_has_error_code(res, "SPELL_LEVEL_EXCEEDED"), "Level-2 spell at Wizard L1 rejected (2024 multiclass spell-level access)")


func test_dual_wielder_feat_and_light_pair() -> void:
    var c := _bram()
    c["inventory"]["equipped_slots"] = {"main_hand": "itm_sword", "off_hand": "itm_dagger"}
    var res := CharacterValidatorScript.validate_character(c, _meta(c))
    _assert_true(_has_error_code(res, "DUAL_WIELD_INVALID_WEAPONS"), "Versatile longsword + dagger off-hand rejected without Dual Wielder")
    var m := _meta(c)
    m["has_dual_wielder_feat"] = true
    res = CharacterValidatorScript.validate_character(c, m)
    _assert_true(not _has_error_code(res, "DUAL_WIELD_INVALID_WEAPONS"), "Dual Wielder feat bypasses Light-weapon requirement")
    c["inventory"]["equipped_slots"] = {"main_hand": "itm_dagger", "off_hand": "itm_dagger"}
    res = CharacterValidatorScript.validate_character(c, _meta(c))
    _assert_true(not _has_error_code(res, "DUAL_WIELD_INVALID_WEAPONS"), "Two Light daggers dual-wield accepted")


func test_attunement_cap() -> void:
    var c := _bram()
    for iid in ["itm_ring", "itm_amulet", "itm_wand"]:
        for i in range((c["inventory"]["items"] as Array).size()):
            if str(c["inventory"]["items"][i]["instance_id"]) == iid:
                c["inventory"]["items"][i]["attuned"] = true
    c["inventory"]["equipped_slots"]["attunement"] = ["itm_ring", "itm_amulet", "itm_wand"]
    var res := CharacterValidatorScript.validate_character(c, _meta(c))
    _assert_true(not _has_error_code(res, "ATTUNEMENT_LIMIT_EXCEEDED"), "3 attuned items at cap accepted")
    (c["inventory"]["items"] as Array).append({"instance_id": "itm_ring2", "base_item_id": "ring", "custom_name": "Second Ring",
        "quantity": 1, "category": "ring", "equipped": true, "properties": [], "requires_attunement": true, "attuned": true})
    c["inventory"]["equipped_slots"]["attunement"] = ["itm_ring", "itm_amulet", "itm_wand", "itm_ring2"]
    res = CharacterValidatorScript.validate_character(c, _meta(c))
    _assert_true(_has_error_code(res, "ATTUNEMENT_LIMIT_EXCEEDED"), "4th attuned item triggers ATTUNEMENT_LIMIT_EXCEEDED")


func test_equip_zero_quantity() -> void:
    var c := _bram()
    c["inventory"]["items"][0]["quantity"] = 0
    var res := CharacterValidatorScript.validate_character(c, _meta(c))
    _assert_true(_has_error_code(res, "EQUIP_ZERO_QUANTITY"), "Equipped item with 0 quantity rejected (inventory-first gate)")


func test_rules_meta_allowances() -> void:
    var fighter_meta := _meta(_bram())
    _assert_true(int(fighter_meta["max_skill_proficiencies"]) == 4, "Fighter+Soldier skill allowance = 2 + 2 = 4")
    var multi := _bram()
    multi["identity"]["class_levels"] = [{"class": "Fighter", "subclass": "Eldritch Knight", "level": 1}, {"class": "Wizard", "subclass": null, "level": 1}]
    _assert_true(int(_meta(multi)["effective_caster_level"]) == 1, "Multiclass EK1/Wizard1 effective caster level = floor(1/3) + 1 (pact separate)")


func test_lan_projection_secrecy_helpers() -> void:
    var hidden_toast := LanProj.project_roll_toast({"display": "Secret perception", "total": 24, "breakdown": "1d20+4"}, true)
    _assert_true(str(hidden_toast["kind"]) == "gm_hidden" and hidden_toast["total"] == null, "Hidden roll toast exposes no total/breakdown")
    var campaign := {
        "session_meta": {"campaign_id": "camp_x", "title": "T", "status": "active", "active_map_id": "m1",
                          "audio_state": {"ambience_id": "amb_dungeon_deep", "master_volume": 0.8, "muted": false}},
        "preloaded_maps": [{
            "id": "m1", "name": "Halls", "ambience_id": "amb_dungeon_deep",
            "grid": {"width_squares": 10, "height_squares": 10, "cell_size_ft": 5, "fog_mode": "reveal_all", "revealed_tiles": [], "terrain_layers": {}, "lights": []},
            "entities": [
                {"id": "e1", "kind": "creature", "name": "Ogre", "size_squares": 2, "position": {"x": 3, "y": 3},
                 "visibility": "visible", "conditions": [], "hp": {"current": 5, "max": 10}, "gm_only": {"notes": "boss"}},
                {"id": "e2", "kind": "creature", "name": "Assassin", "size_squares": 1, "position": {"x": 4, "y": 4},
                 "visibility": "hidden", "conditions": [], "hp": {"current": 20, "max": 20}, "gm_only": {"notes": "surprise"}}
            ]
        }],
        "seats": [{"seat_id": "s1", "player_name": "Alex", "character_id": "char_9f8a1c", "figurine_entity_id": "f1", "connected": true, "peer_token_hash": "abc"}],
        "chronicle_entries": [
            {"id": "c1", "timestamp": "t", "channel": "story", "audience": "all", "text": "public"},
            {"id": "c2", "timestamp": "t", "channel": "rolls", "audience": "gm_only", "text": "secret 24"}
        ]
    }
    var snap := LanProj.project_snapshot_for_players(campaign)
    var ents: Array = snap["active_map"]["entities"]
    _assert_true(ents.size() == 1 and str((ents[0] as Dictionary).get("hp_band", "")) == "bloodied",
        "LanProjection: hidden entity omitted; visible ogre projects hp_band 'bloodied' only")
    _assert_true((snap["chronicle_entries"] as Array).size() == 1, "LanProjection: only audience 'all' chronicle entries projected")


func test_character_creator_scene_boots() -> void:
    # Stub autoloads for the bare SceneTree harness (project.godot provides them in-app).
    for pair in [["res://scripts/autoload/game_state.gd", "GameState"],
                 ["res://scripts/autoload/save_manager.gd", "SaveManager"],
                 ["res://scripts/core/save_store.gd", "SaveStore"]]:
        if root.get_node_or_null(pair[1]) == null:
            var inst = load(pair[0]).new()
            inst.name = pair[1]
            root.add_child(inst)
    var creator_packed := load("res://scenes/character/character_creator.tscn") as PackedScene
    var creator = creator_packed.instantiate()
    root.add_child(creator)
    for i in range(6):
        await process_frame
    var found_state := false
    for lbl in creator.find_children("*", "Label", true, false):
        if str((lbl as Label).text).begins_with("VALID"):
            found_state = true
    _assert_true(found_state, "CharacterCreator boots headless and live-validates Bram as VALID")
    creator.queue_free()
    await process_frame
