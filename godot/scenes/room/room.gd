extends Control
## Phase 1 LAN Create / Join room PoC screen (reached only via Main Menu buttons 1 or 2).
## Demonstrates the v2 filtered sync protocol live: short table code + 8-char routing code,
## HELLO_JOIN/WELCOME handshake with in-memory peer_token, seats, GM-only secrets panel,
## Chronicle Console (story/rolls/combat/table_talk filters), hidden vs public GM rolls
## (ROLL_TOAST gm_hidden has NO die values), pause/resume server gating, seq + resync audit.
## No gameplay, no maps loaded onto clients — lobby + protocol only.

const ThemeScript = preload("res://scripts/ui/parchment_theme.gd")
const RoomCode = preload("res://networking/room_code.gd")
const PacketPolicy = preload("res://networking/packet_policy.gd")

const FILTERS: Array[String] = ["all", "story", "rolls", "combat", "table_talk"]

var _initial_mode: String = "join"
var _join_view: VBoxContainer = null
var _lobby_view: VBoxContainer = null
var _lobby_content: VBoxContainer = null
var _status_label: Label = null
var _name_edit: LineEdit = null
var _code_edit: LineEdit = null
var _manual_edit: LineEdit = null
var _nearby_label: Label = null
var _nearby_box: VBoxContainer = null
var _talk_edit: LineEdit = null
var _formatting: bool = false
var _chronicle_filter: String = "all"
var _toast_lines: Array = []


func _ready() -> void:
    theme = ThemeScript.make_theme()
    add_child(ThemeScript.make_wood_background())

    var net = _net()
    _initial_mode = "join"
    if net != null:
        if str(net.pending_intent) == "host" or net.role == "gm":
            _initial_mode = "host"

    var margin := MarginContainer.new()
    margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    margin.add_theme_constant_override("margin_left", 32)
    margin.add_theme_constant_override("margin_right", 32)
    margin.add_theme_constant_override("margin_top", 22)
    margin.add_theme_constant_override("margin_bottom", 22)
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

    var card := PanelContainer.new()
    card.custom_minimum_size = Vector2(600, 0)
    card.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
    outer.add_child(card)

    var col := VBoxContainer.new()
    col.add_theme_constant_override("separation", 12)
    card.add_child(col)

    _status_label = ThemeScript.style_label(_label("Local Wi-Fi / hotspot only · No accounts · No internet servers"), 20, ThemeScript.OXBLOOD)
    col.add_child(_status_label)

    _build_join_view(col)
    _build_lobby_view(col)

    if net != null:
        net.session_state_changed.connect(_on_session_state)
        net.lobby_changed.connect(_on_lobby_changed)
        net.chronicle_changed.connect(_on_chronicle_changed)
        net.roll_toast.connect(_on_roll_toast)
        net.room_closed.connect(_on_room_closed)
        net.audit_logged.connect(func(_line): _refresh_if_needed())
        net.nearby_rooms_changed.connect(_on_nearby_rooms)

    if net != null and net.role == "gm" and net.is_connected_to_room:
        _refresh_views()
    elif _initial_mode == "host" and net != null:
        var ss = _save_store()
        var profile: Dictionary = ss.load_profile() if ss != null else {}
        net.host_room(str(profile.get("gm_name", "Game Master")), str(profile.get("room_name_default", "TableChronicle Room")), RoomCode.DEFAULT_PORT)
        _refresh_views()
    else:
        if net != null:
            net.ensure_join_beacon()
        _refresh_views()
        _on_nearby_rooms(net.nearby_rooms if net != null else [])


func _label(text: String) -> Label:
    var l := Label.new()
    l.text = text
    return l


func _net():
    return get_node_or_null("/root/NetSession")


func _save_store():
    return get_node_or_null("/root/SaveStore")


func _build_join_view(parent: VBoxContainer) -> void:
    _join_view = VBoxContainer.new()
    _join_view.add_theme_constant_override("separation", 10)
    parent.add_child(_join_view)

    var h := ThemeScript.style_label(_label("Join a Room (by code)"), 34, ThemeScript.OXBLOOD, true, true)
    h.autowrap_mode = TextServer.AUTOWRAP_OFF
    _join_view.add_child(h)
    _join_view.add_child(ThemeScript.style_label(_label("Short table code (CRYP-74 style) resolves via LAN beacon on Android/desktop. In phone/PC browsers use the GM's 8-character join code — it carries IPv4 + port directly."), 20, ThemeScript.INK_MUTED))

    _join_view.add_child(ThemeScript.style_label(_label("Your name at the table"), 22, ThemeScript.INK))
    _name_edit = LineEdit.new()
    _name_edit.custom_minimum_size = Vector2(0, 80)
    _name_edit.max_length = 32
    _name_edit.placeholder_text = "Player name"
    var ss = _save_store()
    if ss != null:
        _name_edit.text = str(ss.load_profile().get("display_name", "Player"))
    _join_view.add_child(_name_edit)

    _join_view.add_child(ThemeScript.style_label(_label("Room code (short XXXX-NN or 8-char XXXX-XXXX)"), 22, ThemeScript.INK))
    _code_edit = LineEdit.new()
    _code_edit.custom_minimum_size = Vector2(0, 88)
    _code_edit.max_length = 9
    _code_edit.placeholder_text = "CRYP-74 or XXXX-XXXX"
    _code_edit.alignment = HORIZONTAL_ALIGNMENT_CENTER
    _code_edit.add_theme_font_override("font", ThemeScript.display_font(700))
    _code_edit.add_theme_font_size_override("font_size", 34)
    _join_view.add_child(_code_edit)

    _join_view.add_child(ThemeScript.style_label(_label("Manual IP:port (optional routing hint — the room code above is still required)"), 19, ThemeScript.INK_MUTED))
    _manual_edit = LineEdit.new()
    _manual_edit.custom_minimum_size = Vector2(0, 76)
    _manual_edit.placeholder_text = "192.168.x.x:7777 (blank = use code)"
    _join_view.add_child(_manual_edit)

    _nearby_label = ThemeScript.style_label(_label(""), 20, ThemeScript.INK_MUTED)
    _nearby_label.visible = false
    _join_view.add_child(_nearby_label)
    _nearby_box = VBoxContainer.new()
    _nearby_box.add_theme_constant_override("separation", 8)
    _join_view.add_child(_nearby_box)

    var join_btn := ThemeScript.make_primary_button("Join Room on LAN")
    join_btn.pressed.connect(_do_join)
    _join_view.add_child(join_btn)

    if OS.has_feature("web"):
        _join_view.add_child(ThemeScript.style_label(_label("Browser note: HTML5 clients join Android/desktop rooms via ws://. Serve this page over http:// on LAN (not https://) so ws:// is allowed."), 19, ThemeScript.INK_MUTED))

    var back_btn := ThemeScript.make_iron_button("Back to Main Menu")
    back_btn.pressed.connect(func():
        var net = _net()
        if net != null:
            net.leave_room(true)
        get_tree().change_scene_to_file("res://scenes/main_menu/main_menu.tscn")
    )
    _join_view.add_child(back_btn)


func _build_lobby_view(parent: VBoxContainer) -> void:
    _lobby_view = VBoxContainer.new()
    _lobby_view.visible = false
    parent.add_child(_lobby_view)
    _lobby_content = VBoxContainer.new()
    _lobby_content.add_theme_constant_override("separation", 10)
    _lobby_view.add_child(_lobby_content)


func _do_join() -> void:
    var net = _net()
    if net == null:
        return
    var raw := _code_edit.text.strip_edges()
    if raw.is_empty() and _manual_edit.text.strip_edges().is_empty():
        _set_status("Enter a room code (or a manual IP:port).", true)
        return
    var ss = _save_store()
    if ss != null:
        ss.update_profile_name(_name_edit.text)
    net.join_room(raw, _name_edit.text, _manual_edit.text)


func _on_session_state(text: String, is_error: bool) -> void:
    _set_status(text, is_error)


func _set_status(text: String, is_error: bool) -> void:
    if _status_label != null:
        _status_label.text = text
        _status_label.add_theme_color_override("font_color", Color("9e1c16") if is_error else ThemeScript.OXBLOOD)


func _on_room_closed(message: String) -> void:
    if message != "Left room." and message != "":
        _set_status(message, true)
    _refresh_views()


func _on_lobby_changed(_seats: Array, _info: Dictionary) -> void:
    _refresh_views()


func _on_chronicle_changed(_entries: Array) -> void:
    _refresh_if_needed()


func _on_roll_toast(toast: Dictionary) -> void:
    _toast_lines.append("%s · %s%s" % [
        str(toast.get("kind", "")),
        str(toast.get("display", "")),
        (" → " + str(toast.get("total"))) if toast.get("total") != null else ""
    ])
    if _toast_lines.size() > 8:
        _toast_lines.pop_front()
    _refresh_if_needed()


func _refresh_if_needed() -> void:
    if _lobby_view != null and _lobby_view.visible:
        _refresh_views()


func _refresh_views() -> void:
    if _join_view == null or _lobby_view == null:
        return
    var net = _net()
    var in_room: bool = net != null and ((net.role == "gm" and net.is_connected_to_room) or (net.role == "player" and net.player_snapshot.size() > 0))
    _join_view.visible = not in_room
    _lobby_view.visible = in_room
    if in_room:
        _rebuild_lobby(net)


func _filter_chips() -> HBoxContainer:
    var row := HBoxContainer.new()
    row.add_theme_constant_override("separation", 6)
    for f in FILTERS:
        var b := Button.new()
        b.text = f.capitalize() if f != "all" else "All"
        b.custom_minimum_size = Vector2(0, 52)
        b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
        b.theme_type_variation = "IronButton" if f != _chronicle_filter else "PrimaryButton"
        b.add_theme_font_size_override("font_size", 18)
        var ff := f
        b.pressed.connect(func():
            _chronicle_filter = ff
            _refresh_views()
        )
        row.add_child(b)
    return row


func _chronicle_rows(entries: Array, show_audience: bool) -> VBoxContainer:
    var box := VBoxContainer.new()
    box.add_theme_constant_override("separation", 6)
    var shown := 0
    for entry in entries:
        if not (entry is Dictionary):
            continue
        if _chronicle_filter != "all" and str(entry.get("channel", "")) != _chronicle_filter:
            continue
        shown += 1
        if shown > 14:
            break
        var row_panel := PanelContainer.new()
        row_panel.add_theme_stylebox_override("panel", ThemeScript.inner_panel_stylebox())
        box.add_child(row_panel)
        var payload: Dictionary = entry.get("payload", {}) if entry.get("payload", {}) is Dictionary else {}
        var line := "[%s] %s" % [str(entry.get("channel", "")), str(payload.get("text", payload))]
        if payload.has("expr"):
            line = "[%s] %s rolled %s → %s" % [str(entry.get("channel", "")), str(payload.get("author", "")), str(payload.get("expr", "")), str(payload.get("total", ""))]
        if show_audience:
            line = "(%s) %s" % [str(entry.get("audience", "")), line]
        var color := ThemeScript.INK if str(entry.get("audience", "all")) == "all" else ThemeScript.OXBLOOD
        row_panel.add_child(ThemeScript.style_label(_label(line), 18, color))
    if shown == 0:
        box.add_child(ThemeScript.style_label(_label("No %s entries yet." % ("chronicle" if _chronicle_filter == "all" else _chronicle_filter)), 18, ThemeScript.INK_MUTED))
    return box


func _rebuild_lobby(net) -> void:
    for child in _lobby_content.get_children():
        _lobby_content.remove_child(child)
        child.queue_free()

    var is_gm: bool = net.role == "gm"

    if is_gm:
        _rebuild_gm_lobby(net)
    else:
        _rebuild_player_lobby(net)

    var enter_btn := ThemeScript.make_primary_button("Enter Table Session")
    enter_btn.pressed.connect(func(): get_tree().change_scene_to_file("res://scenes/table/TableSession.tscn"))
    _lobby_content.add_child(enter_btn)

    var leave_btn := ThemeScript.make_iron_button("Leave Room / Close Room")
    leave_btn.pressed.connect(func():
        net.leave_room(true)
        get_tree().change_scene_to_file("res://scenes/main_menu/main_menu.tscn")
    )
    _lobby_content.add_child(leave_btn)


func _rebuild_gm_lobby(net) -> void:
    var camp: Dictionary = net.campaign_state
    var meta: Dictionary = camp.get("session_meta", {})
    var rules: Dictionary = camp.get("rules", {})

    var h := ThemeScript.style_label(_label("GM Lobby (Host)"), 34, ThemeScript.OXBLOOD, true, true)
    h.autowrap_mode = TextServer.AUTOWRAP_OFF
    _lobby_content.add_child(h)
    _lobby_content.add_child(ThemeScript.style_label(_label(str(meta.get("title", "TableChronicle Room"))), 24, ThemeScript.INK, true, true))

    var code_panel := PanelContainer.new()
    code_panel.add_theme_stylebox_override("panel", ThemeScript.inner_panel_stylebox())
    _lobby_content.add_child(code_panel)
    var code_col := VBoxContainer.new()
    code_col.add_theme_constant_override("separation", 6)
    code_panel.add_child(code_col)
    code_col.add_child(ThemeScript.style_label(_label("Table code (short, share verbally / QR later)"), 19, ThemeScript.INK_MUTED, false, true))
    var big_short := ThemeScript.style_label(_label(str(net.short_code)), 46, ThemeScript.OXBLOOD, true, true)
    big_short.autowrap_mode = TextServer.AUTOWRAP_OFF
    code_col.add_child(big_short)
    code_col.add_child(ThemeScript.style_label(_label("Browser join code (IPv4 inside): %s · ws://%s:%d" % [str(net.room_code), str(net.room_ip if net.get("room_ip") else ""), int(net.bind_port)]), 18, ThemeScript.INK_MUTED, false, true))
    for cand in net.candidate_codes:
        if cand is Dictionary:
            code_col.add_child(ThemeScript.style_label(_label("LAN %s → %s" % [str(cand.get("ip", "")), str(cand.get("code", ""))]), 17, ThemeScript.INK_MUTED, false, true))
    var copy_btn := ThemeScript.make_iron_button("Copy Both Codes")
    var codes_txt := "%s / %s" % [str(net.short_code), str(net.room_code)]
    copy_btn.pressed.connect(func():
        DisplayServer.clipboard_set(codes_txt)
        _set_status("Copied: " + codes_txt, false)
    )
    code_col.add_child(copy_btn)

    _lobby_content.add_child(ThemeScript.style_label(_label("Seats view"), 24, ThemeScript.OXBLOOD, true))
    _lobby_content.add_child(_seat_rows((camp.get("seats", []) as Array), true))

    # GM controls (Phase 1 protocol demos)
    var controls := VBoxContainer.new()
    controls.add_theme_constant_override("separation", 8)
    _lobby_content.add_child(controls)
    var hidden_btn := ThemeScript.make_menu_button("GM Hidden Roll — secret Perception (players see only 'DM rolled')")
    hidden_btn.pressed.connect(func(): net.gm_hidden_roll("Secret Perception vs party", "1d20+4"))
    controls.add_child(hidden_btn)
    var public_btn := ThemeScript.make_menu_button("GM Public d20 Roll (broadcast ROLL_TOAST + chronicle)")
    public_btn.pressed.connect(func(): net.gm_public_roll("Omen check", "1d20"))
    controls.add_child(public_btn)
    var is_paused: bool = bool(rules.get("paused", false))
    var pause_btn := ThemeScript.make_menu_button("Resume Room (accept intents)" if is_paused else "Pause Room (lock player actions)")
    pause_btn.pressed.connect(func(): net.set_paused(not is_paused))
    controls.add_child(pause_btn)

    # GM-only secrets panel
    var secret_panel := PanelContainer.new()
    secret_panel.add_theme_stylebox_override("panel", ThemeScript.inner_panel_stylebox())
    _lobby_content.add_child(secret_panel)
    var sec_col := VBoxContainer.new()
    sec_col.add_theme_constant_override("separation", 6)
    secret_panel.add_child(sec_col)
    sec_col.add_child(ThemeScript.style_label(_label("GM-only on this device (never transmitted)"), 22, ThemeScript.OXBLOOD, true))
    var hidden_ents := 0
    for e in (camp.get("entities", []) as Array):
        if e is Dictionary and str(e.get("visibility", "")) == "hidden":
            hidden_ents += 1
    var gm_chron := 0
    for c in (camp.get("chronicle_entries", []) as Array):
        if c is Dictionary and str(c.get("audience", "")) == "gm_only":
            gm_chron += 1
    var summary_line := "dm_notes: %s\npreloaded_maps held privately: %d (names/seeds never sync) · hidden entities: %d\ngm_only chronicle entries: %d · gm_undo_stack depth: %d · paused: %s" % [
        str(camp.get("dm_notes_global", "")),
        (camp.get("preloaded_maps", []) as Array).size(),
        hidden_ents,
        gm_chron,
        (camp.get("gm_undo_stack", []) as Array).size(),
        str(bool(rules.get("paused", false)))
    ]
    sec_col.add_child(ThemeScript.style_label(_label(summary_line), 18, ThemeScript.INK))
    sec_col.add_child(ThemeScript.style_label(_label("Player snapshots sent via project_for_player(): seats, visible entities (hp_band only), public chronicle, audio config. 0 GM-only keys."), 17, ThemeScript.INK_MUTED))

    # GM chronicle console (full, with audience tags)
    _lobby_content.add_child(ThemeScript.style_label(_label("Chronicle Console (GM sees audience tags)"), 22, ThemeScript.OXBLOOD, true))
    _lobby_content.add_child(_filter_chips())
    _lobby_content.add_child(_chronicle_rows(camp.get("chronicle_entries", []) as Array, true))


func _rebuild_player_lobby(net) -> void:
    var snap: Dictionary = net.player_snapshot
    var sess: Dictionary = snap.get("session", {}) if snap.get("session", {}) is Dictionary else {}

    var h := ThemeScript.style_label(_label("Player Seat"), 34, ThemeScript.OXBLOOD, true, true)
    h.autowrap_mode = TextServer.AUTOWRAP_OFF
    _lobby_content.add_child(h)
    _lobby_content.add_child(ThemeScript.style_label(_label(str(sess.get("title", ""))), 24, ThemeScript.INK, true, true))

    _lobby_content.add_child(_seat_rows((snap.get("seats", []) as Array), false))

    var controls := VBoxContainer.new()
    controls.add_theme_constant_override("separation", 8)
    _lobby_content.add_child(controls)

    var my_id := multiplayer.get_unique_id()
    var already_ready := false
    for s in (snap.get("seats", []) as Array):
        if s is Dictionary and str(s.get("seat_id", "")) == "seat_%d" % my_id:
            already_ready = already_ready or bool(s.get("ready", false))
    var ready_btn := ThemeScript.make_menu_button("Mark Not Ready" if already_ready else "Mark Ready")
    ready_btn.pressed.connect(func(): net.set_my_ready(not already_ready))
    controls.add_child(ready_btn)

    var roll_btn := ThemeScript.make_menu_button("Roll d20 (INTENT_ROLL — rolled on GM, broadcast)")
    roll_btn.pressed.connect(func(): net.player_roll_intent("1d20", "open roll"))
    controls.add_child(roll_btn)

    var talk_row := HBoxContainer.new()
    talk_row.add_theme_constant_override("separation", 8)
    controls.add_child(talk_row)
    _talk_edit = LineEdit.new()
    _talk_edit.placeholder_text = "Table talk… (TABLE_TALK)"
    _talk_edit.custom_minimum_size = Vector2(0, 72)
    _talk_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    talk_row.add_child(_talk_edit)
    var talk_btn := ThemeScript.make_iron_button("Send")
    talk_btn.custom_minimum_size = Vector2(120, 72)
    talk_btn.pressed.connect(func():
        if _talk_edit.text.strip_edges() != "":
            net.player_table_talk(_talk_edit.text)
            _talk_edit.text = ""
    )
    talk_row.add_child(talk_btn)

    # Roll toasts (incl. hidden GM rolls with NO values)
    if _toast_lines.size() > 0:
        var toast_panel := PanelContainer.new()
        toast_panel.add_theme_stylebox_override("panel", ThemeScript.inner_panel_stylebox())
        _lobby_content.add_child(toast_panel)
        var tcol := VBoxContainer.new()
        tcol.add_theme_constant_override("separation", 4)
        toast_panel.add_child(tcol)
        tcol.add_child(ThemeScript.style_label(_label("Roll toasts received"), 20, ThemeScript.OXBLOOD, true))
        for line in _toast_lines:
            tcol.add_child(ThemeScript.style_label(_label("· " + str(line)), 17, ThemeScript.INK))

    # Player chronicle (public only)
    _lobby_content.add_child(ThemeScript.style_label(_label("Chronicle Console (audience 'all' only)"), 22, ThemeScript.OXBLOOD, true))
    _lobby_content.add_child(_filter_chips())
    _lobby_content.add_child(_chronicle_rows(snap.get("chronicle_public", []) as Array, false))

    # Receipt audit panel
    var audit_panel := PanelContainer.new()
    audit_panel.add_theme_stylebox_override("panel", ThemeScript.inner_panel_stylebox())
    _lobby_content.add_child(audit_panel)
    var acol := VBoxContainer.new()
    acol.add_theme_constant_override("separation", 6)
    audit_panel.add_child(acol)
    acol.add_child(ThemeScript.style_label(_label("Device receipt audit"), 21, ThemeScript.OXBLOOD, true))
    var forbidden_count := PacketPolicy.find_forbidden_keys(snap).size()
    var token_masked := str(net.my_peer_token).substr(0, 6) + "…" if str(net.my_peer_token) != "" else "(none)"
    acol.add_child(ThemeScript.style_label(_label(
        "GM-only keys in player RAM: %d · peer_token (in-memory): %s · seat: %s\npaused mirror: %s — server also rejects intents while paused." % [
            forbidden_count, token_masked, str(net.my_seat_id), str(bool(sess.get("paused", false)))
        ]), 17, ThemeScript.INK))
    acol.add_child(ThemeScript.style_label(_label(JSON.stringify(snap, "  ", true)), 15, ThemeScript.INK_MUTED))


func _seat_rows(seats: Array, use_player_name_key: bool) -> VBoxContainer:
    var box := VBoxContainer.new()
    box.add_theme_constant_override("separation", 6)
    for s in seats:
        if not (s is Dictionary):
            continue
        var seat_panel := PanelContainer.new()
        seat_panel.add_theme_stylebox_override("panel", ThemeScript.inner_panel_stylebox())
        box.add_child(seat_panel)
        var row := HBoxContainer.new()
        row.add_theme_constant_override("separation", 14)
        seat_panel.add_child(row)
        var name_txt := str(s.get("player_name", s.get("display_name", "")))
        var is_gm_seat := str(s.get("seat_id", "")) == "gm_host"
        var name_lbl := ThemeScript.style_label(_label("%s · %s" % [name_txt, "GM" if is_gm_seat else "Player"]), 23, ThemeScript.INK)
        name_lbl.autowrap_mode = TextServer.AUTOWRAP_OFF
        name_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
        name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
        row.add_child(name_lbl)
        var state_txt := "Ready" if bool(s.get("ready", false)) else "Not ready"
        if not bool(s.get("connected", true)):
            state_txt += " · offline"
        var state_lbl := ThemeScript.style_label(_label(state_txt), 21, ThemeScript.OXBLOOD)
        state_lbl.autowrap_mode = TextServer.AUTOWRAP_OFF
        state_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
        row.add_child(state_lbl)
    return box


func _on_nearby_rooms(rooms: Array) -> void:
    if _nearby_box == null:
        return
    for c in _nearby_box.get_children():
        c.queue_free()
    if rooms.is_empty():
        _nearby_label.visible = false
        return
    _nearby_label.text = "Nearby rooms on this LAN (native beacon):"
    _nearby_label.visible = true
    for item in rooms:
        if item is Dictionary:
            var label_txt := "%s (%s) — %s" % [str(item.get("room_name", "")), str(item.get("short_code", "")), str(item.get("ip", ""))]
            var b := ThemeScript.make_menu_button(label_txt)
            var sc := str(item.get("short_code", ""))
            b.pressed.connect(func():
                _code_edit.text = sc
                _manual_edit.text = ""
                _set_status("Selected nearby room: " + sc, false)
            )
            _nearby_box.add_child(b)
