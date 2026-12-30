class_name RulesMeta2024
extends RefCounted
## Computes the rules_meta contract consumed by CharacterValidator.validate_character()
## from the 2024 class/background data tables in res://data/rules_2024/.
##
## rules_meta keys:
##   max_skill_proficiencies  (class choices + 2 background skills)
##   max_expertise            (always provided; 0 for classes without Expertise)
##   cantrip_cap              (-1 disables check)
##   prepared_spell_cap       (-1 disables check)
##   max_spell_level_allowed  (highest spell level this character's classes grant)
##   attunement_limit         (3; features may raise it)
##   has_dual_wielder_feat    (bool)
##   effective_caster_level   (Full + floor(Half/2) + floor(Third/3); Warlock pact separate)
##
## DATA NOTE: the JSON tables are STARTER values for levels 1–10 transcribed for this
## project — verify against your PHB 2024 copy and edit the JSON (no code changes needed).

const CLASSES_PATH := "res://data/rules_2024/classes_2024.json"
const BACKGROUNDS_PATH := "res://data/rules_2024/backgrounds_2024.json"
const THIRD_CASTER_SUBCLASSES := ["Eldritch Knight", "Arcane Trickster"]

static var _classes_cache: Dictionary = {}
static var _backgrounds_cache: Dictionary = {}


static func _load_json_dict(path: String) -> Dictionary:
    if not FileAccess.file_exists(path):
        push_warning("RulesMeta2024: missing data file %s — caps disabled." % path)
        return {}
    var parsed = JSON.parse_string(FileAccess.get_file_as_string(path))
    return parsed if parsed is Dictionary else {}


static func _classes() -> Dictionary:
    if _classes_cache.is_empty():
        _classes_cache = _load_json_dict(CLASSES_PATH)
    return _classes_cache


static func _backgrounds() -> Dictionary:
    if _backgrounds_cache.is_empty():
        _backgrounds_cache = _load_json_dict(BACKGROUNDS_PATH)
    return _backgrounds_cache


static func ability_modifier(score: int) -> int:
    return int(floorf(float(score - 10) / 2.0))


## Step-table lookup: highest key <= level (keys are numeric strings).
static func step_lookup(table: Dictionary, level: int) -> int:
    var best := -1
    var best_level := -1
    for k in table.keys():
        var lvl := int(str(k))
        if lvl <= level and lvl > best_level:
            best_level = lvl
            best = int(table[k])
    return maxi(best, 0)


static func class_table(class_name_str: String) -> Dictionary:
    var tables := _classes()
    var t = tables.get(class_name_str, {})
    return t if t is Dictionary else {}


static func caster_kind_for(entry: Dictionary) -> String:
    var base := str(class_table(str(entry.get("class", ""))).get("caster", "none"))
    if str(entry.get("subclass", "")) in THIRD_CASTER_SUBCLASSES:
        return "third"
    return base


static func background_asi_allowed(background_name: String) -> Array:
    var bg = _backgrounds().get(str(background_name), {})
    if bg is Dictionary:
        var arr = bg.get("asi_abilities", [])
        if arr is Array:
            return arr
    return []


static func background_info(background_name: String) -> Dictionary:
    var bg = _backgrounds().get(str(background_name), {})
    return bg if bg is Dictionary else {}


static func total_character_level(char_data: Dictionary) -> int:
    var identity: Dictionary = char_data.get("identity", {})
    var class_levels: Array = identity.get("class_levels", []) if identity.get("class_levels", []) is Array else []
    var total := 0
    for entry in class_levels:
        if entry is Dictionary:
            total += int(entry.get("level", 1))
    return maxi(total, int(identity.get("level", 1)))


static func primary_class_entry(char_data: Dictionary) -> Dictionary:
    var identity: Dictionary = char_data.get("identity", {})
    var class_levels: Array = identity.get("class_levels", []) if identity.get("class_levels", []) is Array else []
    var best: Dictionary = {}
    var best_level := -1
    for entry in class_levels:
        if entry is Dictionary and int(entry.get("level", 0)) > best_level:
            best = entry
            best_level = int(entry.get("level", 0))
    return best


static func build_rules_meta(char_data: Dictionary) -> Dictionary:
    var identity: Dictionary = char_data.get("identity", {})
    var class_levels: Array = identity.get("class_levels", []) if identity.get("class_levels", []) is Array else []
    var tables := _classes()
    var progression: Dictionary = tables.get("_progression", {}) if tables.get("_progression", {}) is Dictionary else {}

    var primary := primary_class_entry(char_data)
    var primary_name := str(primary.get("class", ""))
    var primary_level := int(primary.get("level", total_character_level(char_data)))
    var ptable := class_table(primary_name)

    # Skill proficiencies: class choices + 2 background skills (+ optional extras hook)
    var max_skill_profs := int(ptable.get("skill_choices", 0)) + 2 + int(char_data.get("rules_extras_skill_profs", 0))

    # Expertise grants across ALL classes (sum of step-table values)
    var max_expertise := 0
    for entry in class_levels:
        if not (entry is Dictionary):
            continue
        var t := class_table(str(entry.get("class", "")))
        var grants = t.get("expertise_grants", {})
        if grants is Dictionary:
            max_expertise += step_lookup(grants, int(entry.get("level", 1)))

    # Spellcasting caps from PRIMARY class (2024: caps tracked per class entry)
    var kind := caster_kind_for(primary)
    var cantrip_cap := -1
    var prepared_cap := -1
    var max_spell_level := 9
    if kind == "none":
        cantrip_cap = 0
        prepared_cap = 0
        max_spell_level = 0
    else:
        var cantrip_table = ptable.get("cantrips_by_level", {})
        cantrip_cap = step_lookup(cantrip_table, primary_level) if cantrip_table is Dictionary else 0
        var prepared_cfg = ptable.get("prepared", {})
        if prepared_cfg is Dictionary:
            var mode := str(prepared_cfg.get("mode", ""))
            match mode:
                "ability_plus_level":
                    var ability_key := str(prepared_cfg.get("ability", "int"))
                    var scores: Dictionary = (char_data.get("abilities", {}) as Dictionary).get("scores", {})
                    prepared_cap = maxi(1, ability_modifier(int(scores.get(ability_key, 10))) + primary_level)
                "ability_plus_half_level":
                    var ability_key := str(prepared_cfg.get("ability", "wis"))
                    var scores: Dictionary = (char_data.get("abilities", {}) as Dictionary).get("scores", {})
                    prepared_cap = maxi(1, ability_modifier(int(scores.get(ability_key, 10))) + int(primary_level / 2))
                "ability_plus_third_level":
                    var ability_key := str(prepared_cfg.get("ability", "int"))
                    var scores: Dictionary = (char_data.get("abilities", {}) as Dictionary).get("scores", {})
                    prepared_cap = maxi(1, ability_modifier(int(scores.get(ability_key, 10))) + int(primary_level / 3))
                "known_table":
                    var known = prepared_cfg.get("table", {})
                    prepared_cap = step_lookup(known, primary_level) if known is Dictionary else 0
        var access_table = progression.get(kind, {})
        max_spell_level = step_lookup(access_table, primary_level) if access_table is Dictionary else 0

    # Multiclass effective caster level: Full + floor(Half/2) + floor(Third/3)
    var effective_caster_level := 0
    for entry in class_levels:
        if not (entry is Dictionary):
            continue
        var lvl := int(entry.get("level", 0))
        match caster_kind_for(entry):
            "full":
                effective_caster_level += lvl
            "half":
                effective_caster_level += int(lvl / 2)
            "third":
                effective_caster_level += int(lvl / 3)

    # Dual Wielder feat detection (feats may be strings or {name, tier} dicts)
    var has_dual_wielder := false
    var profs: Dictionary = char_data.get("proficiencies", {})
    var feats: Array = profs.get("feats", []) if profs.get("feats", []) is Array else []
    for feat in feats:
        var feat_name := str(feat) if feat is String else str((feat as Dictionary).get("name", ""))
        if feat_name.to_lower().find("dual wielder") >= 0:
            has_dual_wielder = true

    return {
        "max_skill_proficiencies": max_skill_profs,
        "max_expertise": max_expertise,
        "cantrip_cap": cantrip_cap,
        "prepared_spell_cap": prepared_cap,
        "max_spell_level_allowed": max_spell_level,
        "attunement_limit": int(char_data.get("rules_extras_attunement_limit", 3)),
        "has_dual_wielder_feat": has_dual_wielder,
        "effective_caster_level": effective_caster_level,
        "primary_class": primary_name,
        "caster_kind": kind
    }
