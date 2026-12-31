extends Control
## Phase 2 Character Creator — live validation harness for CharacterValidator.
## Every control change re-runs validate_character(char, RulesMeta2024.build_rules_meta(char))
## and renders inline badges. Save flow:
##   standard mode + errors  -> blocking parchment modal grouped by category
##                              (+ footer "Playing with house rules? Enable Homebrew Rules.")
##   homebrew mode + errors  -> Homebrew Violations Confirmation modal (numbered checklist,
##                              "Confirm & Save with Homebrew Overrides" / "Go Back & Fix")
##                              -> writes code+timestamp into homebrew_violations_ack
##   dirty exit              -> Save & Exit / Discard Changes / Keep Editing

const ThemeScript = preload("res://scripts/ui/parchment_theme.gd")

const ABILITY_LABELS := ["str", "dex", "con", "int", "wis", "cha"]
const CATEGORIES := ["abilities", "skills", "feats", "spellcasting", "equipment", "inventory"]

var _char: Dictionary = {}
var _saved_json: String = ""
var _homebrew_on: bool = false

var _score_edits: Dictionary = {}
var _asi_edits: Dictionary = {}
var _method_select: OptionButton = null
var _name_edit: LineEdit = null
var _species_edit: LineEdit = null
var _class_edit: LineEdit = null
var _level_spin: SpinBox = null
var _background_edit: LineEdit = null
var _skills_edit: LineEdit = null
var _expertise_spin: SpinBox = null
var _dual_wielder_check: CheckButton = null
var _feat_tier: OptionButton = null
var _feat_name: LineEdit = null
var _feat_list_box: VBoxContainer = null
var _caster_check: CheckButton = null
var _cantrip_spin: SpinBox = null
var _prepared_spin: SpinBox = null
var _spell_level_spin: SpinBox = null
var _slot_selects: Dictionary = {} # instance_id -> OptionButton
var _attune_checks: Dictionary = {} # instance_id -> CheckButton
var _results_box: VBoxContainer = null
var _save_btn: Button = null
var _save_state_lbl: Label = null
var _homebrew_check: CheckButton = null
var _ack_lbl: Label = null
var _feats_working: Array = []
var _modal: Control = null


func _default_character() -> Dictionary:
    return {
        "id": "char_9f8a1c",
        "name": "Bram Oakshield",
        "player_name": "Alex",
        "template_source_id": null,
        "rules_edition": "dnd_5e_2024",
        "homebrew_enabled": false,
        "homebrew_violations_ack": [],
        "identity": {
            "gender": "Male", "species": "Goliath", "lineage_or_ancestry": "Stone Giant",
            "class_levels": [{"class": "Fighter", "subclass": "Battle Master", "level": 3}],
            "background": "Soldier", "xp": 900, "alignment": "Lawful Good"
        },
        "abilities": {
            "method": "point_buy_27",
            "base_scores": {"str": 14, "dex": 12, "con": 14, "int": 10, "wis": 13, "cha": 8},
            "scores": {"str": 16, "dex": 12, "con": 15, "int": 10, "wis": 13, "cha": 8},
            "background_asi": {"allowed_abilities": ["str", "dex", "con"], "allocations": {"str": 2, "con": 1}}
        },
        "combat": {
            "hp": {"current": 28, "max": 28, "temp": 0},
            "hit_dice": [{"die": "d10", "total": 3, "spent": 0}],
            "speed_ft": 35, "inspiration": false,
            "death_saves": {"successes": 0, "failures": 0},
            "conditions": [],
            "computed_cache": {"ac": 18, "initiative_bonus": 1, "proficiency_bonus": 2}
        },
        "proficiencies": {
            "armor": ["Light", "Medium", "Heavy", "Shields"],
            "weapons": ["Simple", "Martial"],
            "tools": ["Gaming Set (Dice)", "Vehicles (Land)"],
            "skills": {"Athletics": "proficient", "Perception": "proficient"},
            "languages": ["Common", "Giant"],
            "feats": [{"name": "Tavern Brawler", "tier": "origin", "source": "background:Soldier"}]
        },
        "spellcasting": {"enabled": false, "ability": null, "cantrips": [], "prepared_spells": [], "slots": {}},
        "inventory": {
            "encumbrance_enabled": true,
            "coins": {"cp": 12, "sp": 40, "gp": 25, "ep": 0, "pp": 0},
            "items": [
                {"instance_id": "itm_01", "base_item_id": "longsword", "custom_name": "Sun-Etched Longsword",
                 "rarity": "uncommon", "quantity": 1, "weight_lb": 3.0, "category": "weapon_versatile",
                 "equipped": true, "slot": "main_hand", "properties": ["versatile"],
                 "requires_attunement": false, "attuned": false,
                 "properties_text": "+1 to hit and damage; sheds bright torchlight on command.",
                 "stat_modifiers": [
                     {"target": "attack_roll", "scope": "weapon:longsword", "value": 1},
                     {"target": "damage_roll", "scope": "weapon:longsword", "value": 1}
                 ]},
                {"instance_id": "itm_02", "base_item_id": "greatsword", "custom_name": "Greatsword",
                 "rarity": "mundane", "quantity": 1, "weight_lb": 6.0, "category": "weapon_two_handed",
                 "equipped": false, "slot": null, "properties": ["two_handed", "heavy"],
                 "requires_attunement": false, "attuned": false, "properties_text": "", "stat_modifiers": []},
                {"instance_id": "itm_03", "base_item_id": "shield", "custom_name": "Kite Shield",
                 "rarity": "mundane", "quantity": 1, "weight_lb": 6.0, "category": "shield",
                 "equipped": false, "slot": null, "properties": [],
                 "requires_attunement": false, "attuned": false, "properties_text": "", "stat_modifiers": []},
                {"instance_id": "itm_04", "base_item_id": "chainmail", "custom_name": "Chain Mail",
                 "rarity": "mundane", "quantity": 1, "weight_lb": 55.0, "category": "heavy_armor",
                 "equipped": true, "slot": "armor", "properties": [],
                 "requires_attunement": false, "attuned": false, "properties_text": "", "stat_modifiers": []},
                {"instance_id": "itm_05", "base_item_id": "dagger", "custom_name": "Dagger",
                 "rarity": "mundane", "quantity": 2, "weight_lb": 1.0, "category": "weapon_light",
                 "equipped": false, "slot": null, "properties": ["light", "finesse", "thrown"],
                 "requires_attunement": false, "attuned": false, "properties_text": "", "stat_modifiers": []},
                {"instance_id": "itm_06", "base_item_id": "ring_of_protection", "custom_name": "Ring of Protection",
                 "rarity": "rare", "quantity": 1, "weight_lb": 0.0, "category": "ring",
                 "equipped": false, "slot": null, "properties": [],
                 "requires_attunement": true, "attuned": false,
                 "properties_text": "+1 AC and saving throws while attuned.", "stat_modifiers": []},
                {"instance_id": "itm_07", "base_item_id": "amulet_of_health", "custom_name": "Amulet of Health",
                 "rarity": "rare", "quantity": 1, "weight_lb": 0.1, "category": "amulet",
                 "equipped": false, "slot": null, "properties": [],
                 "requires_attunement": true, "attuned": false, "properties_text": "", "stat_modifiers": []},
                {"instance_id": "itm_08", "base_item_id": "potion_healing", "custom_name": "Potion of Healing",
                 "rarity": "common", "quantity": 2, "weight_lb": 0.5, "category": "potion",
                 "equipped": false, "slot": null, "properties": [],
                 "requires_attunement": false, "attuned": false, "properties_text": "Consumable: 2d4+2 healing.", "stat_modifiers": []}
            ],
            "equipped_slots": {"armor": "itm_04", "main_hand": "itm_01"},
            "undo_stack": []
        },
        "visuals": {
            "portrait_layers": {"body": "base_humanoid_portrait.png", "armor": "armor_chainmail_steel.png",
                                 "weapon_main": "wpn_longsword_sun.png", "weapon_off": "shd_kite_iron.png"},
            "figurine": {"mini_id": "mini_fighter_painted.png", "shape": "round_beveled", "rim_color": "#B8860B", "label": "Bram"}
        },
        "roleplay": {"personality": "", "ideals": "", "bonds": "", "flaws": "", "notes": ""},
        "updated_at": ""
    }


func _ready() -> void:
    theme = ThemeScript.make_theme()
    add_child(ThemeScript.make_wood_background())
    _char = _default_character()
    _feats_working = (_char["proficiencies"] as Dictionary)["feats"].duplicate(true)
    _saved_json = JSON.stringify(_char)

    var margin := MarginContainer.new()
    margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    margin.add_theme_constant_override("margin_left", 30)
    margin.add_theme_constant_override("margin_right", 30)
    margin.add_theme_constant_override("margin_top", 22)
    margin.add_theme_constant_override("margin_bottom", 22)
    add_child(margin)

    var scroll := ScrollContainer.new()
    scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
    margin.add_child(scroll)

    var outer := VBoxContainer.new()
    outer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    outer.size_flags_vertical = Control.SIZE_EXPAND_FILL
    scroll.add_child(outer)

    var header := HBoxContainer.new()
    header.add_theme_constant_override("separation", 12)
    outer.add_child(header)
    var back_btn := ThemeScript.make_iron_button("<  Main Menu")
    back_btn.custom_minimum_size = Vector2(170, 64)
    back_btn.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
    back_btn.pressed.connect(_on_back_pressed)
    header.add_child(back_btn)
    header.add_child(ThemeScript.style_label(_make_label("Create a Character — 2024 Rules Validation", 30, ThemeScript.OXBLOOD, true), 30, ThemeScript.OXBLOOD, true))

    # Phone-first layout (gap review fix): on narrow viewports stack the two
    # columns vertically. The old always-HBox squeezed both columns at 720px,
    # autowrap labels exploded in height and buttons stretched off screen.
    var narrow := get_viewport_rect().size.x < 900.0
    var split: BoxContainer = VBoxContainer.new() if narrow else HBoxContainer.new()
    split.add_theme_constant_override("separation", 18)
    split.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    outer.add_child(split)

    var left := VBoxContainer.new()
    left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    left.size_flags_stretch_ratio = 1.0 if narrow else 1.25
    split.add_child(left)
    var right := VBoxContainer.new()
    right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    split.add_child(right)

    _build_identity_panel(left)
    _build_abilities_panel(left)
    _build_skills_panel(left)
    _build_spells_panel(left)
    _build_equipment_panel(left)
    _build_results_panel(right)
    _build_save_panel(right)

    _mark_dirty()
    _revalidate()


func _make_label(text: String, size: int, color: Color, display: bool = false) -> Label:
    var l := Label.new()
    l.text = text
    return ThemeScript.style_label(l, size, color, display)


func _panel(title: String) -> VBoxContainer:
    var holder := PanelContainer.new()
    holder.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    var last_parent := _last_added_panel_parent()
    last_parent.add_child(holder)
    var col := VBoxContainer.new()
    col.add_theme_constant_override("separation", 8)
    holder.add_child(col)
    col.add_child(_make_label(title, 22, ThemeScript.OXBLOOD, true))
    return col


var _left_ref: VBoxContainer = null
var _right_ref: VBoxContainer = null


func _last_added_panel_parent() -> VBoxContainer:
    return _current_panel_parent


var _current_panel_parent: VBoxContainer = null


func _build_identity_panel(parent: VBoxContainer) -> void:
    _current_panel_parent = parent
    var col := _panel("Identity & Class")
    _name_edit = _line_edit(col, "Name", str(_char["name"]))
    _species_edit = _line_edit(col, "Species", str((_char["identity"] as Dictionary)["species"]))
    _class_edit = _line_edit(col, "Class (Subclass)", "Fighter (Battle Master)")
    _level_spin = _spin(col, "Character Level", 1, 20, 3)
    _background_edit = _line_edit(col, "Background", str((_char["identity"] as Dictionary)["background"]))


func _build_abilities_panel(parent: VBoxContainer) -> void:
    _current_panel_parent = parent
    var col := _panel("Ability Scores (live-validated)")
    _method_select = OptionButton.new()
    _method_select.add_item("Point Buy (27)", 0)
    _method_select.add_item("Standard Array", 1)
    _method_select.add_item("Manual", 2)
    _method_select.select(0)
    _method_select.custom_minimum_size = Vector2(0, 64)
    _method_select.item_selected.connect(func(_i): _mark_dirty())
    col.add_child(_method_select)

    var grid := GridContainer.new()
    grid.columns = 6
    grid.add_theme_constant_override("h_separation", 8)
    grid.add_theme_constant_override("v_separation", 6)
    col.add_child(grid)
    for key in ABILITY_LABELS:
        grid.add_child(_make_label(key.to_upper(), 18, ThemeScript.INK_MUTED))
    var base_scores: Dictionary = (_char["abilities"] as Dictionary)["base_scores"]
    for key in ABILITY_LABELS:
        var edit := LineEdit.new()
        edit.text = str(int(base_scores.get(key, 10)))
        edit.custom_minimum_size = Vector2(0, 62)
        edit.alignment = HORIZONTAL_ALIGNMENT_CENTER
        edit.add_theme_font_size_override("font_size", 24)
        edit.text_changed.connect(func(_t): _sync_scores_from_inputs())
        _score_edits[key] = edit
        grid.add_child(edit)
    col.add_child(_make_label("Final = base + Background ASI (Soldier may add to STR / DEX / CON only; total must be +3)", 16, ThemeScript.INK_MUTED))
    for key in ["str", "dex", "con"]:
        var asi_val := 0
        var alloc: Dictionary = ((_char["abilities"] as Dictionary)["background_asi"] as Dictionary)["allocations"]
        asi_val = int(alloc.get(key, 0))
        _asi_edits[key] = _spin(col, "Background ASI +%s" % key.to_upper(), 0, 2, asi_val)


func _build_skills_panel(parent: VBoxContainer) -> void:
    _current_panel_parent = parent
    var col := _panel("Skills, Expertise & Feats")
    _skills_edit = _line_edit(col, "Skill proficiencies (comma-separated)", "Athletics, Perception")
    _expertise_spin = _spin(col, "Expertise selections (Fighter grants 0; Rogue 2 @1st/4 @6th)", 0, 6, 0)
    _dual_wielder_check = CheckButton.new()
    _dual_wielder_check.text = "Has Dual Wielder feat (off-hand need not be Light)"
    _dual_wielder_check.toggled.connect(func(_v): _mark_dirty())
    col.add_child(_dual_wielder_check)

    var feat_row := HBoxContainer.new()
    feat_row.add_theme_constant_override("separation", 8)
    col.add_child(feat_row)
    _feat_tier = OptionButton.new()
    _feat_tier.add_item("origin", 0)
    _feat_tier.add_item("general", 1)
    _feat_tier.add_item("epic_boon", 2)
    _feat_tier.select(1)
    _feat_tier.custom_minimum_size = Vector2(180, 60)
    feat_row.add_child(_feat_tier)
    _feat_name = LineEdit.new()
    _feat_name.placeholder_text = "Feat name (e.g. Great Weapon Master)"
    _feat_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    _feat_name.custom_minimum_size = Vector2(0, 60)
    feat_row.add_child(_feat_name)
    var add_feat := ThemeScript.make_iron_button("Add Feat")
    add_feat.custom_minimum_size = Vector2(150, 60)
    add_feat.pressed.connect(_on_add_feat)
    feat_row.add_child(add_feat)
    _feat_list_box = VBoxContainer.new()
    col.add_child(_feat_list_box)
    _render_feat_list()


func _build_spells_panel(parent: VBoxContainer) -> void:
    _current_panel_parent = parent
    var col := _panel("Spellcasting Caps")
    _caster_check = CheckButton.new()
    _caster_check.text = "Spellcasting enabled (class/subclass/feat grants it)"
    _caster_check.button_pressed = false
    _caster_check.toggled.connect(func(_v): _mark_dirty())
    col.add_child(_caster_check)
    _cantrip_spin = _spin(col, "Class cantrips known (Fighter cap 0; Wizard L1 cap 5)", 0, 12, 0)
    _prepared_spin = _spin(col, "Class spells prepared/known", 0, 30, 0)
    _spell_level_spin = _spin(col, "Highest prepared spell level", 1, 9, 1)
    col.add_child(_make_label("Feat-granted spells (Magic Initiate) are tagged source feat: and exempt — not modeled in this harness.", 16, ThemeScript.INK_MUTED))


func _build_equipment_panel(parent: VBoxContainer) -> void:
    _current_panel_parent = parent
    var col := _panel("Equipment Slot Resolver (Two-Handed / Dual-Wield / Attunement)")
    var items: Array = (_char["inventory"] as Dictionary)["items"]
    var equipped_slots: Dictionary = (_char["inventory"] as Dictionary)["equipped_slots"]
    var slot_owner := {} # slot -> instance_id
    for slot_name in equipped_slots.keys():
        slot_owner[str(slot_name)] = str(equipped_slots[slot_name])

    for item in items:
        if not (item is Dictionary):
            continue
        var iid := str(item.get("instance_id", ""))
        var row := HBoxContainer.new()
        row.add_theme_constant_override("separation", 8)
        col.add_child(row)
        var lbl := _make_label("%s (%s)" % [str(item.get("custom_name", iid)), str(item.get("category", ""))], 17, ThemeScript.INK)
        lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
        lbl.autowrap_mode = TextServer.AUTOWRAP_OFF
        lbl.clip_text = true
        row.add_child(lbl)

        var select := OptionButton.new()
        select.add_item("—", 0)
        select.add_item("armor", 1)
        select.add_item("main_hand", 2)
        select.add_item("off_hand", 3)
        select.add_item("ring", 4)
        select.custom_minimum_size = Vector2(190, 58)
        var current_slot := ""
        for slot_name in slot_owner.keys():
            if str(slot_owner[slot_name]) == iid:
                current_slot = slot_name
        match current_slot:
            "armor": select.select(1)
            "main_hand": select.select(2)
            "off_hand": select.select(3)
            "ring": select.select(4)
        select.item_selected.connect(func(_i): _mark_dirty())
        _slot_selects[iid] = select
        row.add_child(select)

        if bool(item.get("requires_attunement", false)):
            var att := CheckButton.new()
            att.text = "Attuned"
            att.button_pressed = false
            att.toggled.connect(func(_v): _mark_dirty())
            _attune_checks[iid] = att
            row.add_child(att)
    col.add_child(_make_label("Two-handed weapons lock both hands · off-hand weapons need Light pair or Dual Wielder · 3 attunement cap.", 16, ThemeScript.INK_MUTED))


func _build_results_panel(parent: VBoxContainer) -> void:
    _current_panel_parent = parent
    var col := _panel("Validation Result (live)")
    _save_state_lbl = _make_label("—", 20, ThemeScript.INK)
    col.add_child(_save_state_lbl)
    var results_scroll := ScrollContainer.new()
    results_scroll.custom_minimum_size = Vector2(0, 460)
    results_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
    col.add_child(results_scroll)
    _results_box = VBoxContainer.new()
    _results_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    results_scroll.add_child(_results_box)


func _build_save_panel(parent: VBoxContainer) -> void:
    _current_panel_parent = parent
    var col := _panel("Save Gate & Homebrew Override")
    _homebrew_check = CheckButton.new()
    _homebrew_check.text = "Playing with house rules? Enable Homebrew Rules."
    _homebrew_check.toggled.connect(_on_homebrew_toggled)
    col.add_child(_homebrew_check)
    _save_btn = ThemeScript.make_primary_button("Save Character")
    _save_btn.pressed.connect(_on_save_pressed)
    _save_btn.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
    col.add_child(_save_btn)
    _ack_lbl = _make_label("homebrew_violations_ack: (none)", 16, ThemeScript.INK_MUTED)
    _ack_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    col.add_child(_ack_lbl)
    var back2 := ThemeScript.make_iron_button("Back to Main Menu")
    back2.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
    back2.custom_minimum_size = Vector2(0, 84)
    back2.pressed.connect(_on_back_pressed)
    col.add_child(back2)


func _line_edit(parent: VBoxContainer, caption: String, initial: String) -> LineEdit:
    parent.add_child(_make_label(caption, 17, ThemeScript.INK_MUTED))
    var e := LineEdit.new()
    e.text = initial
    e.custom_minimum_size = Vector2(0, 60)
    e.text_changed.connect(func(_t): _mark_dirty())
    parent.add_child(e)
    return e


func _spin(parent: VBoxContainer, caption: String, min_v: int, max_v: int, initial: int) -> SpinBox:
    parent.add_child(_make_label(caption, 17, ThemeScript.INK_MUTED))
    var s := SpinBox.new()
    s.min_value = min_v
    s.max_value = max_v
    s.value = initial
    s.custom_minimum_size = Vector2(0, 58)
    s.value_changed.connect(func(_v): _mark_dirty())
    parent.add_child(s)
    return s


func _on_add_feat() -> void:
    var name_txt := _feat_name.text.strip_edges()
    if name_txt.is_empty():
        return
    _feats_working.append({"name": name_txt, "tier": _feat_tier.get_item_text(_feat_tier.selected), "source": "user"})
    _feat_name.text = ""
    _render_feat_list()
    _mark_dirty()


func _render_feat_list() -> void:
    for c in _feat_list_box.get_children():
        _feat_list_box.remove_child(c)
        c.queue_free()
    for i in range(_feats_working.size()):
        var feat: Dictionary = _feats_working[i]
        var row := HBoxContainer.new()
        _feat_list_box.add_child(row)
        var lbl := _make_label("· %s [%s]" % [str(feat.get("name", "")), str(feat.get("tier", ""))], 16, ThemeScript.INK)
        lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
        row.add_child(lbl)
        var rm := ThemeScript.make_iron_button("x")
        rm.custom_minimum_size = Vector2(56, 44)
        var idx := i
        rm.pressed.connect(func():
            _feats_working.remove_at(idx)
            _render_feat_list()
            _mark_dirty()
        )
        row.add_child(rm)


func _on_homebrew_toggled(value: bool) -> void:
    _homebrew_on = value
    _char["homebrew_enabled"] = value
    _mark_dirty()


func _sync_scores_from_inputs() -> void:
    var abilities: Dictionary = _char["abilities"]
    var base: Dictionary = abilities["base_scores"]
    var asi: Dictionary = (abilities["background_asi"] as Dictionary)["allocations"]
    for key in ABILITY_LABELS:
        base[key] = int(str((_score_edits[key] as LineEdit).text).to_int())
    asi["str"] = int((_asi_edits["str"] as SpinBox).value)
    asi["dex"] = int((_asi_edits["dex"] as SpinBox).value)
    asi["con"] = int((_asi_edits["con"] as SpinBox).value)
    # Final scores = base + ASI (what the validator's point-buy range check reads as base_scores)
    var scores: Dictionary = abilities["scores"]
    for key in ABILITY_LABELS:
        scores[key] = int(base.get(key, 10)) + int(asi.get(key, 0))


func _collect_character() -> Dictionary:
    _sync_scores_from_inputs()
    var method_idx := _method_select.selected
    (_char["abilities"] as Dictionary)["method"] = ["point_buy_27", "standard_array", "manual"][method_idx]
    _char["name"] = _name_edit.text
    (_char["identity"] as Dictionary)["species"] = _species_edit.text
    (_char["identity"] as Dictionary)["background"] = _background_edit.text
    var class_txt := _class_edit.text
    var cls := class_txt
    var subclass: Variant = null
    var paren := class_txt.find("(")
    if paren >= 0:
        cls = class_txt.substr(0, paren).strip_edges()
        subclass = class_txt.substr(paren + 1).replace(")", "").strip_edges()
    (_char["identity"] as Dictionary)["class_levels"] = [{"class": cls, "subclass": subclass, "level": int(_level_spin.value)}]
    (_char["abilities"] as Dictionary)["background_asi"] = {
        "allowed_abilities": RulesMeta2024.background_asi_allowed(str((_char["identity"] as Dictionary)["background"])),
        "allocations": ((_char["abilities"] as Dictionary)["background_asi"] as Dictionary)["allocations"]
    }

    var skills := {}
    for raw_skill in _skills_edit.text.split(","):
        var skill_name := str(raw_skill).strip_edges()
        if skill_name != "":
            skills[skill_name] = "proficient"
    var expertise_left := int(_expertise_spin.value)
    for skill_name in skills.keys():
        if expertise_left > 0:
            skills[skill_name] = "expertise"
            expertise_left -= 1
    (_char["proficiencies"] as Dictionary)["skills"] = skills
    (_char["proficiencies"] as Dictionary)["feats"] = _feats_working.duplicate(true)

    (_char["spellcasting"] as Dictionary)["enabled"] = _caster_check.button_pressed
    var cantrips := []
    for i in range(int(_cantrip_spin.value)):
        cantrips.append({"id": "cantrip_%d" % i, "name": "Cantrip %d" % (i + 1), "level": 0, "source": "class"})
    var prepared := []
    for i in range(int(_prepared_spin.value)):
        prepared.append({"id": "spell_%d" % i, "name": "Spell %d" % (i + 1), "level": int(_spell_level_spin.value), "source": "class"})
    (_char["spellcasting"] as Dictionary)["cantrips"] = cantrips
    (_char["spellcasting"] as Dictionary)["prepared_spells"] = prepared

    var equipped_slots := {}
    for iid in _slot_selects.keys():
        var sel: OptionButton = _slot_selects[iid]
        var slot_txt := sel.get_item_text(sel.selected)
        if slot_txt != "—":
            equipped_slots[slot_txt] = iid
    for iid in _attune_checks.keys():
        var chk: CheckButton = _attune_checks[iid]
        for i in range((_char["inventory"] as Dictionary)["items"].size()):
            var item: Dictionary = (_char["inventory"] as Dictionary)["items"][i]
            if str(item.get("instance_id", "")) == iid:
                item["attuned"] = chk.button_pressed
                if chk.button_pressed and not equipped_slots.has("attunement"):
                    equipped_slots["attunement"] = [iid]
                elif chk.button_pressed:
                    var arr = equipped_slots["attunement"]
                    if arr is Array and not (iid in arr):
                        arr.append(iid)
                    elif arr is String and str(arr) != iid:
                        equipped_slots["attunement"] = [str(arr), iid]
    (_char["inventory"] as Dictionary)["equipped_slots"] = equipped_slots
    return _char


func _mark_dirty() -> void:
    _revalidate()


func _revalidate() -> void:
    var char_now := _collect_character()
    var rules_meta := RulesMeta2024.build_rules_meta(char_now)
    if _dual_wielder_check.button_pressed:
        rules_meta["has_dual_wielder_feat"] = true
    var result := CharacterValidator.validate_character(char_now, rules_meta)
    GameState.has_unsaved_character_edits = JSON.stringify(char_now) != _saved_json
    GameState.draft_character = char_now
    _render_results(result, rules_meta)


func _render_results(result: Dictionary, rules_meta: Dictionary) -> void:
    for c in _results_box.get_children():
        _results_box.remove_child(c)
        c.queue_free()

    var homebrew: bool = bool(result.get("homebrew_enabled", false))
    var errors: Array = result.get("errors", [])
    var overrides: Array = result.get("homebrew_overrides", [])
    var warnings: Array = result.get("warnings", [])

    var status_txt := "VALID — can save"
    var status_col := Color("2f5d2a")
    if homebrew and overrides.size() > 0:
        status_txt = "%d rule override(s) — Homebrew confirmation required on Save" % overrides.size()
        status_col = Color("8a5a12")
    elif errors.size() > 0:
        status_txt = "BLOCKED — %d violation(s)" % errors.size()
        status_col = Color("9e1c16")
    _save_state_lbl.text = status_txt
    _save_state_lbl.add_theme_color_override("font_color", status_col)

    _results_box.add_child(_make_label("rules_meta: %s L%d · skills ≤ %d · expertise ≤ %d · cantrips ≤ %d · prepared ≤ %d · max spell L%d" % [
        str(rules_meta.get("primary_class", "?")), int((_char["identity"] as Dictionary)["class_levels"][0].get("level", 1)),
        int(rules_meta.get("max_skill_proficiencies", 0)), int(rules_meta.get("max_expertise", 0)),
        int(rules_meta.get("cantrip_cap", 0)), int(rules_meta.get("prepared_spell_cap", 0)),
        int(rules_meta.get("max_spell_level_allowed", 0))
    ], 15, ThemeScript.INK_MUTED))

    for err in errors:
        _results_box.add_child(_issue_row(err, Color("9e1c16"), "BLOCKING"))
    for ov in overrides:
        _results_box.add_child(_issue_row(ov, Color("8a5a12"), "OVERRIDE"))
    for warn in warnings:
        _results_box.add_child(_issue_row(warn, Color("7a5a1e"), "WARNING"))
    if errors.is_empty() and overrides.is_empty() and warnings.is_empty():
        _results_box.add_child(_make_label("No violations. Equipment slots resolved; avatar layers would sync from passing items.", 17, ThemeScript.INK))


func _issue_row(issue: Dictionary, color: Color, tag: String) -> PanelContainer:
    var panel := PanelContainer.new()
    panel.add_theme_stylebox_override("panel", ThemeScript.inner_panel_stylebox())
    _results_box.add_child(panel)
    var col := VBoxContainer.new()
    col.add_theme_constant_override("separation", 3)
    panel.add_child(col)
    col.add_child(_make_label("[%s · %s] %s" % [tag, str(issue.get("category", "")), str(issue.get("code", ""))], 16, color))
    col.add_child(_make_label(str(issue.get("message", "")), 16, ThemeScript.INK))
    col.add_child(_make_label("%s · %s" % [str(issue.get("rule_ref", "")), str(issue.get("suggested_fix", ""))], 14, ThemeScript.INK_MUTED))
    return panel


func _on_save_pressed() -> void:
    var char_now := _collect_character()
    var rules_meta := RulesMeta2024.build_rules_meta(char_now)
    if _dual_wielder_check.button_pressed:
        rules_meta["has_dual_wielder_feat"] = true
    var result := CharacterValidator.validate_character(char_now, rules_meta)

    if bool(result.get("requires_homebrew_confirmation", false)):
        _show_homebrew_modal(result)
        return
    if not bool(result.get("can_save", false)):
        _show_blocking_modal(result)
        return
    _commit_save(char_now)


func _commit_save(char_now: Dictionary) -> void:
    char_now["updated_at"] = SaveStore.now_iso()
    _saved_json = JSON.stringify(char_now)
    GameState.has_unsaved_character_edits = false
    var lib := SaveManager.load_local_bundle()
    var replaced := false
    for i in range((lib["characters"] as Array).size()):
        if lib["characters"][i] is Dictionary and str(lib["characters"][i].get("id", "")) == str(char_now.get("id", "")):
            lib["characters"][i] = char_now.duplicate(true)
            replaced = true
    if not replaced:
        (lib["characters"] as Array).append(char_now.duplicate(true))
    SaveManager.save_local_bundle(lib)
    _show_info_modal("Character Saved", "%s passed validation and was saved to the local library (user://save_data/library.tcjson).%s" % [
        str(char_now.get("name", "")),
        "" if (char_now.get("homebrew_violations_ack", []) as Array).is_empty() else "\nHomebrew overrides acknowledged: %d (visible to GM in Party Overview)." % (char_now.get("homebrew_violations_ack", []) as Array).size()
    ])


func _show_blocking_modal(result: Dictionary) -> void:
    _close_modal()
    var col := _modal_shell("Save Blocked — Rules Violations")
    var by_cat := {}
    for err in result.get("errors", []):
        var cat := str(err.get("category", "general"))
        if not by_cat.has(cat):
            by_cat[cat] = []
        by_cat[cat].append(err)
    var cat_order := ["abilities", "skills", "feats", "spellcasting", "equipment", "inventory", "general"]
    var body_txt := ""
    for cat in cat_order:
        if by_cat.has(cat):
            body_txt += "— %s —\n" % cat.to_upper()
            for err in by_cat[cat]:
                body_txt += "• %s\n    %s\n" % [str(err.get("message", "")), str(err.get("suggested_fix", ""))]
    var body := Label.new()
    body.text = body_txt
    ThemeScript.style_label(body, 17, ThemeScript.INK)
    col.add_child(body)
    col.add_child(_make_label("Jump to Field / Quick Fix land on the matching control in the full creator (Phase 2 UI polish).", 14, ThemeScript.INK_MUTED))
    var hb_toggle := ThemeScript.make_menu_button("Playing with house rules? Enable Homebrew Rules.")
    hb_toggle.pressed.connect(func():
        _homebrew_check.button_pressed = true
        _close_modal()
    )
    col.add_child(hb_toggle)
    var ok_btn := ThemeScript.make_iron_button("Go Back & Fix")
    ok_btn.pressed.connect(_close_modal)
    col.add_child(ok_btn)


func _show_homebrew_modal(result: Dictionary) -> void:
    _close_modal()
    var col := _modal_shell("Homebrew Violations — Confirm Overrides")
    var overrides: Array = result.get("homebrew_overrides", [])
    var body_txt := "Saving will bypass these 2024 rules (never silent — each is recorded for the GM):\n\n"
    for i in range(overrides.size()):
        var ov: Dictionary = overrides[i]
        body_txt += "%d. [%s] %s\n" % [i + 1, str(ov.get("code", "")), str(ov.get("message", ""))]
    var body := Label.new()
    body.text = body_txt
    ThemeScript.style_label(body, 17, ThemeScript.INK)
    col.add_child(body)
    var confirm := ThemeScript.make_primary_button("Confirm & Save with Homebrew Overrides")
    confirm.pressed.connect(func():
        var ack := CharacterValidator.build_homebrew_ack_records(overrides, SaveStore.now_iso())
        _char["homebrew_violations_ack"] = ack
        _render_ack()
        _close_modal()
        _commit_save(_char)
    )
    col.add_child(confirm)
    var back := ThemeScript.make_iron_button("Go Back & Fix")
    back.pressed.connect(_close_modal)
    col.add_child(back)


func _render_ack() -> void:
    var ack: Array = _char.get("homebrew_violations_ack", [])
    if ack.is_empty():
        _ack_lbl.text = "homebrew_violations_ack: (none)"
        return
    var txt := "homebrew_violations_ack (%d):" % ack.size()
    for a in ack:
        txt += "\n· %s @ %s" % [str(a.get("code", "")), str(a.get("acknowledged_at", ""))]
    _ack_lbl.text = txt


func _show_info_modal(title: String, body_txt: String) -> void:
    _close_modal()
    var col := _modal_shell(title)
    var body := Label.new()
    body.text = body_txt
    ThemeScript.style_label(body, 17, ThemeScript.INK)
    col.add_child(body)
    var ok_btn := ThemeScript.make_menu_button("Back to Character Sheet")
    ok_btn.pressed.connect(_close_modal)
    col.add_child(ok_btn)


func _on_back_pressed() -> void:
    if GameState.has_unsaved_character_edits:
        _show_exit_guard()
        return
    get_tree().change_scene_to_file("res://scenes/main_menu/main_menu.tscn")


func _show_exit_guard() -> void:
    _close_modal()
    var col := _modal_shell("Unsaved Changes")
    col.add_child(_make_label("This character has edits that are not saved. What should happen to them?", 18, ThemeScript.INK))
    var save_exit := ThemeScript.make_primary_button("Save & Exit")
    save_exit.pressed.connect(func():
        _close_modal()
        _on_save_pressed()
        if not GameState.has_unsaved_character_edits or bool(_char.get("homebrew_enabled", false)):
            get_tree().change_scene_to_file("res://scenes/main_menu/main_menu.tscn")
    )
    col.add_child(save_exit)
    var discard := ThemeScript.make_menu_button("Discard Changes")
    discard.pressed.connect(func():
        GameState.has_unsaved_character_edits = false
        _close_modal()
        get_tree().change_scene_to_file("res://scenes/main_menu/main_menu.tscn")
    )
    col.add_child(discard)
    var keep := ThemeScript.make_iron_button("Keep Editing")
    keep.pressed.connect(_close_modal)
    col.add_child(keep)


func _close_modal() -> void:
    if _modal != null:
        _modal.queue_free()
        _modal = null


func _modal_shell(title: String) -> VBoxContainer:
    _close_modal()
    _modal = Control.new()
    _modal.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    _modal.mouse_filter = Control.MOUSE_FILTER_STOP
    add_child(_modal)
    var scrim := ColorRect.new()
    scrim.color = Color(0.05, 0.03, 0.02, 0.78)
    scrim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    _modal.add_child(scrim)
    var mscroll := ScrollContainer.new()
    mscroll.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    mscroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
    _modal.add_child(mscroll)
    var center := CenterContainer.new()
    center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    center.size_flags_vertical = Control.SIZE_EXPAND_FILL
    mscroll.add_child(center)
    var card := PanelContainer.new()
    card.custom_minimum_size = Vector2(620, 0)
    center.add_child(card)
    var col := VBoxContainer.new()
    col.add_theme_constant_override("separation", 14)
    card.add_child(col)
    col.add_child(_make_label(title, 28, ThemeScript.OXBLOOD, true))
    return col
