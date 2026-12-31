extends Control
## Phase 1 Main Menu: EXACTLY 5 buttons with exact labels, parchment nine-patch from
## res://assets/images/ui_parchment_bg.png, oak table backdrop from external PNG, Cinzel +
## EB Garamond from external .ttf files. NO scenario list on the home screen.
## Character creation / full adventure continuation are scheduled for later phases and
## show honest scope notes here (no fake gameplay). Saved/Exported Game Data provides a
## working offline local JSON export/import proof for profile & recent-room data.

const ThemeScript = preload("res://scripts/ui/parchment_theme.gd")

const MAIN_ITEMS: Array[String] = [
    "Create a Room (GM)",
    "Join a Room (by code)",
    "Create a Character (new/edit/copy as template)",
    "Saved/Exported Game Data",
    "Continue Last Adventure / My Characters"
]

var _modal: Control = null
var _import_dialog: FileDialog = null
var _imported_profile_candidate: Dictionary = {}


func _ready() -> void:
    theme = ThemeScript.make_theme()
    add_child(ThemeScript.make_wood_background())

    var margin := MarginContainer.new()
    margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    margin.add_theme_constant_override("margin_left", 36)
    margin.add_theme_constant_override("margin_right", 36)
    margin.add_theme_constant_override("margin_top", 26)
    margin.add_theme_constant_override("margin_bottom", 26)
    add_child(margin)

    var scroll := ScrollContainer.new()
    scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
    scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
    margin.add_child(scroll)

    var outer := VBoxContainer.new()
    outer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    outer.size_flags_vertical = Control.SIZE_EXPAND_FILL
    outer.alignment = BoxContainer.ALIGNMENT_CENTER
    scroll.add_child(outer)

    var frame_card := PanelContainer.new()
    frame_card.add_theme_stylebox_override("panel", ThemeScript.gold_frame_stylebox())
    frame_card.custom_minimum_size = Vector2(610, 0)
    frame_card.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
    outer.add_child(frame_card)

    var card := PanelContainer.new()
    card.name = "ParchmentPanel"
    card.add_theme_stylebox_override("panel", ThemeScript.panel_stylebox())
    frame_card.add_child(card)

    var col := VBoxContainer.new()
    col.add_theme_constant_override("separation", 22)
    card.add_child(col)

    var title_lbl := ThemeScript.style_label(_label("TableChronicle"), 48, ThemeScript.OXBLOOD, true, true)
    title_lbl.autowrap_mode = TextServer.AUTOWRAP_OFF
    col.add_child(title_lbl)
    var sub_lbl := ThemeScript.style_label(_label("Offline LAN Companion · D&D 5e (2024)"), 22, ThemeScript.INK_MUTED, false, true, false)
    sub_lbl.autowrap_mode = TextServer.AUTOWRAP_OFF
    col.add_child(sub_lbl)

    var buttons_box := VBoxContainer.new()
    buttons_box.name = "MainMenuButtons"
    buttons_box.add_theme_constant_override("separation", 16)
    buttons_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    col.add_child(buttons_box)

    var b0 := ThemeScript.make_menu_button(MAIN_ITEMS[0])
    b0.name = "BtnCreateRoom"
    b0.pressed.connect(_on_create_room)
    buttons_box.add_child(b0)

    var b1 := ThemeScript.make_menu_button(MAIN_ITEMS[1])
    b1.name = "BtnJoinRoom"
    b1.pressed.connect(_on_join_room)
    buttons_box.add_child(b1)

    var b2 := ThemeScript.make_menu_button(MAIN_ITEMS[2])
    b2.name = "BtnCreateCharacter"
    b2.pressed.connect(_on_create_character_placeholder)
    buttons_box.add_child(b2)

    var b3 := ThemeScript.make_menu_button(MAIN_ITEMS[3])
    b3.name = "BtnSavedData"
    b3.pressed.connect(_on_saved_data)
    buttons_box.add_child(b3)

    var b4 := ThemeScript.make_menu_button(MAIN_ITEMS[4])
    b4.name = "BtnContinue"
    b4.pressed.connect(_on_continue_placeholder)
    buttons_box.add_child(b4)


func _label(text: String) -> Label:
    var l := Label.new()
    l.text = text
    return l


func _net():
    return get_node_or_null("/root/NetSession")


func _save_store():
    return get_node_or_null("/root/SaveStore")


func _on_create_room() -> void:
    var net = _net()
    if net != null:
        net.pending_intent = "host"
    get_tree().change_scene_to_file("res://scenes/room/room.tscn")


func _on_join_room() -> void:
    var net = _net()
    if net != null:
        net.pending_intent = "join"
        net.ensure_join_beacon()
    get_tree().change_scene_to_file("res://scenes/room/room.tscn")


func _on_create_character_placeholder() -> void:
    # Phase 2 Character Creator: live CharacterValidator badges, equipment slot
    # conflict resolver, Homebrew Override confirmation flow, unsaved-changes guard.
    get_tree().change_scene_to_file("res://scenes/character/character_creator.tscn")


func _on_continue_placeholder() -> void:
    var recent_lines: Array[String] = []
    var ss = _save_store()
    if ss != null:
        var profile: Dictionary = ss.load_profile()
        var recent: Array = profile.get("recent_rooms", [])
        for r in recent:
            if r is Dictionary:
                recent_lines.append("• %s (%s%s) — last used as %s" % [
                    str(r.get("room_name", "")), str(r.get("short_code", "")),
                    (" / " + str(r.get("routing_code", ""))) if str(r.get("routing_code", "")) != "" else "",
                    str(r.get("last_role", "player"))
                ])
    var history_text := "\n".join(recent_lines) if recent_lines.size() > 0 else "No rooms played from this device yet."
    _show_info_modal(
        "Continue Last Adventure / My Characters",
        "Adventure state (maps, combat, fog, summaries) is built in Phases 2–4 — nothing is faked in Phase 1.\n\n" +
        "Local non-secret room history saved on this device (user://save_data/profile.json):\n" + history_text + "\n\n" +
        "Character sheets and end-of-session Chronicle summaries will use the JSON schemas in res://schemas/ and join rooms via Join a Room (by code)."
    )


func _close_modal() -> void:
    if _modal != null:
        _modal.queue_free()
        _modal = null
    if _import_dialog != null:
        _import_dialog.queue_free()
        _import_dialog = null


func _modal_shell(title: String) -> VBoxContainer:
    _close_modal()
    _modal = Control.new()
    _modal.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    _modal.mouse_filter = Control.MOUSE_FILTER_STOP
    add_child(_modal)

    # Dim scrim is purely a lighting overlay; dialog surface itself is external parchment PNG.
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
    card.custom_minimum_size = Vector2(580, 0)
    card.theme = theme
    center.add_child(card)

    var col := VBoxContainer.new()
    col.add_theme_constant_override("separation", 16)
    card.add_child(col)
    col.add_child(ThemeScript.style_label(_label(title), 34, ThemeScript.OXBLOOD, true, true))
    return col


func _show_info_modal(title: String, body: String) -> void:
    var col := _modal_shell(title)
    var scroll := ScrollContainer.new()
    scroll.custom_minimum_size = Vector2(540, 380)
    scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
    col.add_child(scroll)
    scroll.add_child(ThemeScript.style_label(_label(body), 24, ThemeScript.INK))
    var close_btn := ThemeScript.make_menu_button("Back to Main Menu")
    close_btn.pressed.connect(_close_modal)
    col.add_child(close_btn)


func _on_saved_data() -> void:
    _open_data_modal()


func _open_data_modal(message: String = "") -> void:
    var ss = _save_store()
    var profile: Dictionary = ss.load_profile() if ss != null else {}
    var col := _modal_shell("Saved / Exported Game Data")

    var body := "Offline-first local storage path on this device:\nuser://save_data/\n\n" + \
        "Phase 1 exports/imports local profile + non-secret recent-room metadata as a checksummed JSON bundle (SHA-256 verified). Character, map, room, summary and transcript schemas are in res://schemas/.\n\n" + \
        "Local display name (saved on this device):"
    col.add_child(ThemeScript.style_label(_label(body), 23, ThemeScript.INK))

    var name_edit := LineEdit.new()
    name_edit.custom_minimum_size = Vector2(0, 84)
    name_edit.text = str(profile.get("display_name", "Player"))
    name_edit.max_length = 32
    col.add_child(name_edit)

    var save_name_btn := ThemeScript.make_menu_button("Save Local Display Name")
    save_name_btn.pressed.connect(func():
        if ss != null:
            ss.update_profile_name(name_edit.text)
            _open_data_modal("Saved locally to user://save_data/profile.json.")
    )
    col.add_child(save_name_btn)

    var export_btn := ThemeScript.make_menu_button("Export Profile JSON (local + download on Web)")
    export_btn.pressed.connect(func():
        if ss != null:
            var res: Dictionary = ss.export_profile_to_local()
            if bool(res["ok"]):
                _open_data_modal("Exported to:\n" + str(res["path"]) + ("\n(and offered as a browser download on HTML5)." if OS.has_feature("web") else ""))
            else:
                _open_data_modal("Export failed writing to local user:// storage.")
    )
    col.add_child(export_btn)

    var import_btn := ThemeScript.make_menu_button("Import JSON File…")
    import_btn.pressed.connect(func(): _open_import_picker())
    col.add_child(import_btn)

    if message != "":
        col.add_child(ThemeScript.style_label(_label(message), 22, ThemeScript.OXBLOOD))

    var close_btn := ThemeScript.make_menu_button("Back to Main Menu")
    close_btn.pressed.connect(_close_modal)
    col.add_child(close_btn)


func _open_import_picker() -> void:
    _close_modal()
    _import_dialog = FileDialog.new()
    _import_dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE
    _import_dialog.access = FileDialog.ACCESS_FILESYSTEM
    _import_dialog.use_native_dialog = not OS.has_feature("web")
    _import_dialog.filters = PackedStringArray(["*.tcjson ; TableChronicle JSON", "*.json ; JSON files"])
    _import_dialog.title = "Select TableChronicle JSON"
    add_child(_import_dialog)
    _import_dialog.file_selected.connect(_on_import_file_selected)
    _import_dialog.popup_centered(Vector2i(700, 540))


func _on_import_file_selected(path: String) -> void:
    var text := FileAccess.get_file_as_string(path)
    if text.length() > 26 * 1024 * 1024:
        _open_data_modal("Import refused: file exceeds size limit.")
        return
    var ss = _save_store()
    var parsed: Dictionary = ss.parse_bundle_text(text)
    if not bool(parsed["ok"]):
        _open_data_modal("Import failed validation:\n" + str(parsed["error"]))
        return
    var bundle: Dictionary = parsed["bundle"]
    if str(bundle.get("bundle_type", "")) != "local_profile":
        _open_data_modal("Valid TableChronicle %s bundle (checksum OK). Full adventure/character imports are wired to gameplay systems in later phases — Phase 1 imports local_profile bundles into local storage." % str(bundle.get("bundle_type", "")))
        return
    _imported_profile_candidate = (bundle["profile"] as Dictionary).duplicate(true)
    var col := _modal_shell("Confirm Import (with backup)")
    col.add_child(ThemeScript.style_label(_label(
        "Checksum and schema version verified.\n\nThis will update local display name and recent-room history. Your current local profile will first be backed up next to profile.json as profile.preimport.json."),
        24, ThemeScript.INK))
    var confirm_btn := ThemeScript.make_primary_button("Confirm Import")
    confirm_btn.pressed.connect(func():
        DirAccess.make_dir_recursive_absolute("user://save_data")
        if FileAccess.file_exists(ss.PROFILE_PATH):
            DirAccess.copy_absolute(ss.PROFILE_PATH, "user://save_data/profile.preimport.json")
        ss.save_profile(_imported_profile_candidate)
        _open_data_modal("Import complete. Previous profile backed up to profile.preimport.json.")
    )
    col.add_child(confirm_btn)
    var cancel_btn := ThemeScript.make_menu_button("Cancel")
    cancel_btn.pressed.connect(func(): _open_data_modal())
    col.add_child(cancel_btn)
