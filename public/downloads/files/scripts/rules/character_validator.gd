class_name CharacterValidator
extends RefCounted
## Pure, deterministic validator for TableChronicle (D&D 5e 2024 rules).
## Evaluates ability generation, proficiencies/feats, spellcasting caps,
## inventory-first rules, and equipment slot conflicts, plus Homebrew gating.
##
## Result shape (schemas/validation_result.schema.json):
##   { is_valid, can_save, homebrew_enabled, requires_homebrew_confirmation,
##     errors[], homebrew_overrides[], warnings[] }
## Each error: { code, severity:"blocking", category, field, message, rule_ref, suggested_fix }
##
## Runs on: any choice change (inline badges), Equip/Use taps, and as the blocking
## Save gate when homebrew_enabled == false. With homebrew_enabled == true, blocking
## errors move to homebrew_overrides (requires deliberate confirmation, never silent).

const STANDARD_ARRAY := [15, 14, 13, 12, 10, 8]
const POINT_BUY_COSTS := {
    8: 0, 9: 1, 10: 2, 11: 3, 12: 4, 13: 5, 14: 7, 15: 9
}
const ABILITY_KEYS := ["str", "dex", "con", "int", "wis", "cha"]

const FULL_CASTER_CLASSES := ["Bard", "Cleric", "Druid", "Sorcerer", "Wizard"]
const HALF_CASTER_CLASSES := ["Paladin", "Ranger"]
const THIRD_CASTER_SUBCLASSES := ["Eldritch Knight", "Arcane Trickster"]

const SLOT_CAPACITIES := {
    "armor": 1,
    "main_hand": 1,
    "off_hand": 1,
    "cloak": 1,
    "boots": 1,
    "gloves": 1,
    "helm": 1,
    "amulet": 1,
    "rings": 2,
    "attunement": 3
}

const SLOT_ALLOWED_CATEGORIES := {
    "armor": ["light_armor", "medium_armor", "heavy_armor"],
    "main_hand": ["weapon_one_handed", "weapon_versatile", "weapon_two_handed", "wand", "staff", "focus"],
    "off_hand": ["weapon_light", "weapon_one_handed", "shield", "focus", "torch"],
    "cloak": ["cloak", "wondrous"],
    "boots": ["boots", "wondrous"],
    "gloves": ["gloves", "bracers", "wondrous"],
    "helm": ["helm", "circlet", "wondrous"],
    "amulet": ["amulet", "necklace", "wondrous"],
    "rings": ["ring"],
    "attunement": [] # Checked via requires_attunement flag
}


static func validate_character(char_data: Dictionary, rules_meta: Dictionary = {}) -> Dictionary:
    var errors: Array[Dictionary] = []
    var warnings: Array[Dictionary] = []
    var homebrew_enabled: bool = bool(char_data.get("homebrew_enabled", false))

    _validate_abilities(char_data, errors, warnings)
    _validate_proficiencies_and_feats(char_data, errors, warnings, rules_meta)
    _validate_spellcasting(char_data, errors, warnings, rules_meta)
    var item_index: Dictionary = _validate_inventory_items(char_data, errors, warnings)
    _validate_equipment_slots(char_data, item_index, errors, warnings, rules_meta)

    var homebrew_overrides: Array[Dictionary] = []
    var blocking_errors: Array[Dictionary] = []

    for err in errors:
        if homebrew_enabled:
            var override_entry := err.duplicate(true)
            override_entry["requires_ack"] = true
            homebrew_overrides.append(override_entry)
        else:
            blocking_errors.append(err)

    var is_valid := blocking_errors.is_empty()
    var requires_homebrew_confirmation := homebrew_enabled and not homebrew_overrides.is_empty()

    return {
        "is_valid": is_valid,
        "can_save": is_valid,
        "homebrew_enabled": homebrew_enabled,
        "requires_homebrew_confirmation": requires_homebrew_confirmation,
        "errors": blocking_errors,
        "homebrew_overrides": homebrew_overrides,
        "warnings": warnings
    }


static func build_homebrew_ack_records(homebrew_overrides: Array, timestamp_iso: String) -> Array[Dictionary]:
    var records: Array[Dictionary] = []
    for entry in homebrew_overrides:
        if not (entry is Dictionary):
            continue
        records.append({
            "code": str(entry.get("code", "UNKNOWN_OVERRIDE")),
            "category": str(entry.get("category", "general")),
            "field": str(entry.get("field", "")),
            "message": str(entry.get("message", "")),
            "acknowledged_at": timestamp_iso
        })
    return records


static func _add_error(
    errors: Array[Dictionary],
    code: String,
    category: String,
    field: String,
    message: String,
    rule_ref: String,
    suggested_fix: String = ""
) -> void:
    errors.append({
        "code": code,
        "severity": "blocking",
        "category": category,
        "field": field,
        "message": message,
        "rule_ref": rule_ref,
        "suggested_fix": suggested_fix
    })


static func _add_warning(
    warnings: Array[Dictionary],
    code: String,
    category: String,
    field: String,
    message: String,
    rule_ref: String
) -> void:
    warnings.append({
        "code": code,
        "severity": "warning",
        "category": category,
        "field": field,
        "message": message,
        "rule_ref": rule_ref
    })


static func _validate_abilities(char_data: Dictionary, errors: Array[Dictionary], warnings: Array[Dictionary]) -> void:
    var abilities: Dictionary = char_data.get("abilities", {})
    var method := str(abilities.get("method", "manual"))
    var scores: Dictionary = abilities.get("scores", {})
    var base_scores: Dictionary = abilities.get("base_scores", scores)

    for key in ABILITY_KEYS:
        var raw_val = scores.get(key, 10)
        if not (raw_val is int or raw_val is float):
            _add_error(errors, "ABILITY_INVALID_TYPE", "abilities", "abilities.scores.%s" % key,
                "Ability score '%s' must be a number." % key.to_upper(),
                "PHB 2024: Generating Ability Scores")
            continue
        var val := int(raw_val)
        if val < 0:
            _add_error(errors, "ABILITY_NEGATIVE", "abilities", "abilities.scores.%s" % key,
                "Ability score '%s' cannot be negative." % key.to_upper(),
                "PHB 2024: Generating Ability Scores")

    match method:
        "standard_array":
            var base_vals: Array[int] = []
            for key in ABILITY_KEYS:
                base_vals.append(int(base_scores.get(key, 0)))
            base_vals.sort()
            var expected: Array[int] = []
            for v in STANDARD_ARRAY:
                expected.append(int(v))
            expected.sort()
            if base_vals != expected:
                _add_error(errors, "ABILITY_STANDARD_ARRAY_MISMATCH", "abilities", "abilities.scores",
                    "Standard Array requires exact scores 15, 14, 13, 12, 10, 8 before modifiers.",
                    "PHB 2024: Standard Array",
                    "Assign each value from [15, 14, 13, 12, 10, 8] once.")
        "point_buy_27":
            var total_cost := 0
            var out_of_range := false
            for key in ABILITY_KEYS:
                var score := int(base_scores.get(key, 8))
                if score < 8 or score > 15:
                    out_of_range = true
                else:
                    total_cost += int(POINT_BUY_COSTS[score])
            if out_of_range:
                _add_error(errors, "ABILITY_POINT_BUY_RANGE", "abilities", "abilities.scores",
                    "Point Buy base scores must be between 8 and 15 before background bonuses.",
                    "PHB 2024: Point Buy",
                    "Clamp base scores to 8–15.")
            if total_cost > 27:
                _add_error(errors, "ABILITY_POINT_BUY_EXCEEDED", "abilities", "abilities.scores",
                    "Point Buy spent %d of 27 allowed points." % total_cost,
                    "PHB 2024: Point Buy",
                    "Lower one or more base ability scores.")
        "manual":
            for key in ABILITY_KEYS:
                if int(scores.get(key, 10)) > 20:
                    _add_warning(warnings, "ABILITY_ABOVE_20", "abilities", "abilities.scores.%s" % key,
                        "%s score exceeds 20." % key.to_upper(),
                        "PHB 2024: Ability Score Maximum")

    # Background ASI check (2024: +2/+1 or +1/+1/+1 across 3 allowed abilities)
    var bg_asi: Dictionary = abilities.get("background_asi", {})
    if not bg_asi.is_empty():
        var allowed_abilities: Array = bg_asi.get("allowed_abilities", []) if bg_asi.get("allowed_abilities", []) is Array else []
        var allocations: Dictionary = bg_asi.get("allocations", {}) if bg_asi.get("allocations", {}) is Dictionary else {}
        var sum_bonus := 0
        var non_zero_count := 0
        for ability_key in allocations.keys():
            var bonus := int(allocations[ability_key])
            if bonus < 0:
                _add_error(errors, "BG_ASI_NEGATIVE", "abilities", "abilities.background_asi",
                    "Background ability bonus cannot be negative.", "PHB 2024: Backgrounds")
                continue
            if bonus > 0:
                non_zero_count += 1
                sum_bonus += bonus
                if not allowed_abilities.is_empty() and not (str(ability_key) in allowed_abilities):
                    _add_error(errors, "BG_ASI_DISALLOWED_ABILITY", "abilities", "abilities.background_asi",
                        "Cannot apply background bonus to %s for this background." % str(ability_key).to_upper(),
                        "PHB 2024: Backgrounds")
        if sum_bonus != 3:
            _add_error(errors, "BG_ASI_INVALID_TOTAL", "abilities", "abilities.background_asi",
                "Background ability bonuses must total +3 (got +%d)." % sum_bonus,
                "PHB 2024: Backgrounds",
                "Allocate +2/+1 or +1/+1/+1.")
        elif non_zero_count not in [2, 3]:
            _add_error(errors, "BG_ASI_INVALID_SPLIT", "abilities", "abilities.background_asi",
                "Background ability bonuses must split across 2 or 3 abilities.",
                "PHB 2024: Backgrounds")


static func _validate_proficiencies_and_feats(
    char_data: Dictionary,
    errors: Array[Dictionary],
    warnings: Array[Dictionary],
    rules_meta: Dictionary
) -> void:
    var identity: Dictionary = char_data.get("identity", {})
    var class_levels: Array = identity.get("class_levels", []) if identity.get("class_levels", []) is Array else []
    var total_level := 0
    for entry in class_levels:
        if entry is Dictionary:
            total_level += int(entry.get("level", 1))
    total_level = maxi(total_level, int(identity.get("level", 1)))

    var profs: Dictionary = char_data.get("proficiencies", {})
    var skills: Dictionary = profs.get("skills", {}) if profs.get("skills", {}) is Dictionary else {}
    var expertise_count := 0
    var prof_count := 0
    for skill_name in skills.keys():
        var rank := str(skills[skill_name])
        match rank:
            "proficient":
                prof_count += 1
            "expertise":
                prof_count += 1
                expertise_count += 1
            "none", "":
                pass
            _:
                _add_warning(warnings, "SKILL_UNKNOWN_RANK", "skills", "proficiencies.skills.%s" % skill_name,
                    "Unknown skill rank '%s' on %s." % [rank, skill_name], "PHB 2024: Skills")

    var max_skill_profs := int(rules_meta.get("max_skill_proficiencies", 0))
    if max_skill_profs > 0 and prof_count > max_skill_profs:
        _add_error(errors, "SKILL_PROF_CAP_EXCEEDED", "skills", "proficiencies.skills",
            "Character has %d skill proficiencies, exceeding the allowed %d." % [prof_count, max_skill_profs],
            "PHB 2024: Skill Proficiencies",
            "Remove excess skill proficiencies or enable Homebrew Rules.")

    # Expertise cap applies only when rules_meta defines one (classes without Expertise
    # supply max_expertise = 0 via RulesMeta2024; absent key means "not evaluated").
    if rules_meta.has("max_expertise"):
        var max_expertise := int(rules_meta.get("max_expertise", 0))
        if expertise_count > max_expertise:
            _add_error(errors, "EXPERTISE_CAP_EXCEEDED", "skills", "proficiencies.skills",
                "Character has %d Expertise selections, exceeding the allowed %d." % [expertise_count, max_expertise],
                "PHB 2024: Expertise")

    var feats: Array = profs.get("feats", []) if profs.get("feats", []) is Array else []
    for feat in feats:
        if not (feat is Dictionary):
            continue
        var tier := str(feat.get("tier", "general"))
        var feat_name := str(feat.get("name", "Feat"))
        if tier == "epic_boon" and total_level < 19:
            _add_error(errors, "FEAT_EPIC_BOON_LEVEL", "feats", "proficiencies.feats",
                "Epic Boon '%s' requires character level 19+." % feat_name,
                "PHB 2024: Epic Boons")
        elif tier == "general" and total_level < 4:
            _add_error(errors, "FEAT_GENERAL_LEVEL", "feats", "proficiencies.feats",
                "General feat '%s' requires character level 4+." % feat_name,
                "PHB 2024: Feats")


static func _validate_spellcasting(
    char_data: Dictionary,
    errors: Array[Dictionary],
    warnings: Array[Dictionary],
    rules_meta: Dictionary
) -> void:
    var spellcasting: Dictionary = char_data.get("spellcasting", {})
    var enabled := bool(spellcasting.get("enabled", false))
    var cantrips: Array = spellcasting.get("cantrips", []) if spellcasting.get("cantrips", []) is Array else []
    var prepared: Array = spellcasting.get("prepared_spells", []) if spellcasting.get("prepared_spells", []) is Array else []

    var class_cantrips := 0
    var non_feat_prepared := 0

    for entry in cantrips:
        var source := str(entry.get("source", "class")) if entry is Dictionary else "class"
        if not source.begins_with("feat:") and not source.begins_with("species:"):
            class_cantrips += 1

    for entry in prepared:
        var source := str(entry.get("source", "class")) if entry is Dictionary else "class"
        if not source.begins_with("feat:") and not source.begins_with("species:"):
            non_feat_prepared += 1

    if not enabled and (class_cantrips > 0 or non_feat_prepared > 0):
        _add_error(errors, "SPELLCASTING_NOT_ENABLED", "spellcasting", "spellcasting",
            "Character cannot prepare or cast class spells without a spellcasting class/feature.",
            "PHB 2024: Spellcasting",
            "Remove class spells, enable a spellcasting class/subclass, or enable Homebrew Rules.")

    var cantrip_cap := int(rules_meta.get("cantrip_cap", -1))
    if cantrip_cap >= 0 and class_cantrips > cantrip_cap:
        _add_error(errors, "CANTRIP_CAP_EXCEEDED", "spellcasting", "spellcasting.cantrips",
            "Prepared/known class cantrips (%d) exceed cap (%d)." % [class_cantrips, cantrip_cap],
            "PHB 2024: Spellcasting")

    var prepared_cap := int(rules_meta.get("prepared_spell_cap", -1))
    if prepared_cap >= 0 and non_feat_prepared > prepared_cap:
        _add_error(errors, "PREPARED_SPELL_CAP_EXCEEDED", "spellcasting", "spellcasting.prepared_spells",
            "Prepared class spells (%d) exceed cap (%d)." % [non_feat_prepared, prepared_cap],
            "PHB 2024: Spellcasting")

    var max_spell_level := int(rules_meta.get("max_spell_level_allowed", 9))
    for entry in prepared:
        if entry is Dictionary:
            var spell_lvl := int(entry.get("level", 1))
            if spell_lvl > max_spell_level:
                _add_error(errors, "SPELL_LEVEL_EXCEEDED", "spellcasting", "spellcasting.prepared_spells",
                    "Spell '%s' (level %d) exceeds max allowed spell level %d." % [
                        str(entry.get("name", "Spell")), spell_lvl, max_spell_level
                    ],
                    "PHB 2024: Spellcasting")

    var slots: Dictionary = spellcasting.get("slots", {}) if spellcasting.get("slots", {}) is Dictionary else {}
    for lvl_key in slots.keys():
        var slot_data = slots[lvl_key]
        if slot_data is Dictionary:
            var max_slots := int(slot_data.get("max", 0))
            var expended := int(slot_data.get("expended", 0))
            if expended > max_slots:
                _add_warning(warnings, "SPELL_SLOTS_OVER_EXPENDED", "spellcasting", "spellcasting.slots.%s" % lvl_key,
                    "Expended spell slots exceed maximum for level %s." % str(lvl_key),
                    "PHB 2024: Spell Slots")


static func _validate_inventory_items(
    char_data: Dictionary,
    errors: Array[Dictionary],
    warnings: Array[Dictionary]
) -> Dictionary:
    var inventory: Dictionary = char_data.get("inventory", {})
    var items: Array = inventory.get("items", []) if inventory.get("items", []) is Array else []
    var index := {}

    for item in items:
        if not (item is Dictionary):
            continue
        var instance_id := str(item.get("instance_id", ""))
        if instance_id != "":
            index[instance_id] = item
        var qty := int(item.get("quantity", 0))
        if qty < 0:
            _add_error(errors, "ITEM_NEGATIVE_QUANTITY", "inventory", "inventory.items",
                "Item '%s' cannot have negative quantity." % str(item.get("custom_name", instance_id)),
                "PHB 2024: Equipment")
        if bool(item.get("equipped", false)) and qty <= 0:
            _add_error(errors, "EQUIP_ZERO_QUANTITY", "inventory", "inventory.items",
                "Cannot equip '%s' with 0 quantity in inventory." % str(item.get("custom_name", instance_id)),
                "PHB 2024: Equipment",
                "Add the item to inventory or unequip it.")

    return index


static func _validate_equipment_slots(
    char_data: Dictionary,
    item_index: Dictionary,
    errors: Array[Dictionary],
    warnings: Array[Dictionary],
    rules_meta: Dictionary
) -> void:
    var inventory: Dictionary = char_data.get("inventory", {})
    var equipped_slots: Dictionary = inventory.get("equipped_slots", {}) if inventory.get("equipped_slots", {}) is Dictionary else {}
    var profs: Dictionary = char_data.get("proficiencies", {})
    var armor_profs: Array = profs.get("armor", []) if profs.get("armor", []) is Array else []
    var has_dual_wielder := bool(rules_meta.get("has_dual_wielder_feat", false))

    var main_hand_item: Dictionary = {}
    var off_hand_item: Dictionary = {}
    var attunement_count := 0

    for slot_name in equipped_slots.keys():
        var slot_str := str(slot_name)
        var capacity := int(SLOT_CAPACITIES.get(slot_str, 1))
        var entries: Array = []

        var raw_val = equipped_slots[slot_name]
        if raw_val is Array:
            entries = raw_val
        elif str(raw_val) != "":
            entries = [str(raw_val)]

        if entries.size() > capacity:
            _add_error(errors, "SLOT_CAPACITY_EXCEEDED", "equipment", "inventory.equipped_slots.%s" % slot_str,
                "Slot '%s' holds %d items (max %d)." % [slot_str, entries.size(), capacity],
                "PHB 2024: Equipment Slots")

        var allowed_cats: Array = SLOT_ALLOWED_CATEGORIES.get(slot_str, [])
        for id_val in entries:
            var item_id := str(id_val)
            if not item_index.has(item_id):
                _add_error(errors, "EQUIP_MISSING_FROM_INVENTORY", "equipment", "inventory.equipped_slots.%s" % slot_str,
                    "Equipped item '%s' is not present in inventory." % item_id,
                    "PHB 2024: Equipment",
                    "Add the item to inventory before equipping.")
                continue

            var item: Dictionary = item_index[item_id]
            var category := str(item.get("category", ""))
            var item_name := str(item.get("custom_name", item.get("base_item_id", item_id)))

            if slot_str != "attunement" and not allowed_cats.is_empty() and not (category in allowed_cats):
                _add_error(errors, "EQUIP_SLOT_CATEGORY_MISMATCH", "equipment", "inventory.equipped_slots.%s" % slot_str,
                    "'%s' (%s) cannot be equipped in slot '%s'." % [item_name, category, slot_str],
                    "PHB 2024: Equipment Slots")

            if bool(item.get("requires_attunement", false)) and bool(item.get("attuned", false)):
                attunement_count += 1

            if slot_str == "main_hand":
                main_hand_item = item
            elif slot_str == "off_hand":
                off_hand_item = item

            if slot_str == "armor" and not _is_armor_proficient(category, armor_profs):
                _add_warning(warnings, "ARMOR_NOT_PROFICIENT", "equipment", "inventory.equipped_slots.armor",
                    "Not proficient with '%s'; disadvantage on STR/DEX D20 tests and no spellcasting." % item_name,
                    "PHB 2024: Armor Proficiency")

    # Two-handed weapon conflicts
    if not main_hand_item.is_empty():
        var mh_props: Array = main_hand_item.get("properties", []) if main_hand_item.get("properties", []) is Array else []
        var mh_cat := str(main_hand_item.get("category", ""))
        var mh_name := str(main_hand_item.get("custom_name", "Main-hand weapon"))
        var is_two_handed := mh_cat == "weapon_two_handed" or ("two_handed" in mh_props)

        if is_two_handed and not off_hand_item.is_empty():
            var oh_name := str(off_hand_item.get("custom_name", "Off-hand item"))
            _add_error(errors, "EQUIP_TWO_HANDED_CONFLICT", "equipment", "inventory.equipped_slots",
                "'%s' (Two-Handed) cannot be equipped together with '%s'." % [mh_name, oh_name],
                "PHB 2024: Weapon Properties (Two-Handed)",
                "Unequip '%s' or switch to a one-handed weapon." % oh_name)

        # Dual-wielding validation
        if not off_hand_item.is_empty():
            var oh_cat := str(off_hand_item.get("category", ""))
            var oh_name := str(off_hand_item.get("custom_name", "Off-hand item"))
            if oh_cat != "shield" and oh_cat != "focus" and oh_cat != "torch":
                var mh_light := "light" in mh_props
                var oh_props: Array = off_hand_item.get("properties", []) if off_hand_item.get("properties", []) is Array else []
                var oh_light := "light" in oh_props
                if not has_dual_wielder and not (mh_light and oh_light):
                    _add_error(errors, "DUAL_WIELD_INVALID_WEAPONS", "equipment", "inventory.equipped_slots",
                        "Dual-wielding '%s' and '%s' requires Light weapons or the Dual Wielder feat." % [mh_name, oh_name],
                        "PHB 2024: Two-Weapon Fighting")

    # Shield proficiency warning
    if not off_hand_item.is_empty() and str(off_hand_item.get("category", "")) == "shield":
        if not ("Shields" in armor_profs or "shields" in armor_profs):
            _add_warning(warnings, "SHIELD_NOT_PROFICIENT", "equipment", "inventory.equipped_slots.off_hand",
                "Not proficient with Shields; disadvantage on STR/DEX D20 tests and no spellcasting.",
                "PHB 2024: Armor Proficiency")

    # Attunement cap
    var max_attunement := int(rules_meta.get("attunement_limit", SLOT_CAPACITIES["attunement"]))
    if attunement_count > max_attunement:
        _add_error(errors, "ATTUNEMENT_LIMIT_EXCEEDED", "equipment", "inventory.equipped_slots.attunement",
            "Attuned to %d items (limit %d)." % [attunement_count, max_attunement],
            "PHB 2024: Attunement")


static func _is_armor_proficient(category: String, armor_profs: Array) -> bool:
    var normalized: Array[String] = []
    for p in armor_profs:
        normalized.append(str(p).to_lower())
    match category:
        "light_armor":
            return "light" in normalized or "light armor" in normalized
        "medium_armor":
            return "medium" in normalized or "medium armor" in normalized
        "heavy_armor":
            return "heavy" in normalized or "heavy armor" in normalized
        _:
            return true
