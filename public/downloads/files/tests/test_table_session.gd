extends SceneTree
## TableSession scene + controller verification (headless).
## Run: godot --headless --path . -s res://tests/test_table_session.gd

const TS_SCENE := "res://scenes/table/TableSession.tscn"
const NetSessionScript = preload("res://networking/net_session.gd")

var _passed := 0
var _failed := 0
var gs = null # GameState autoload node (globals are not resolvable at -s compile time)


func _initialize() -> void:
    _run.call_deferred()


func _check(cond: bool, label: String) -> void:
    if cond:
        _passed += 1
        print("  PASS  " + label)
    else:
        _failed += 1
        push_error("  FAIL  " + label)


func _autoload(node_name: String, path: String) -> Node:
    var n = root.get_node_or_null(node_name)
    if n == null:
        n = load(path).new()
        n.name = node_name
        root.add_child(n)
    return n


func _gm_only_rolls(net) -> Array:
    var out: Array = []
    for c in (net.campaign_state.get("chronicle_entries", []) as Array):
        if c is Dictionary and str(c.get("audience", "")) == "gm_only" and str(c.get("channel", "")) == "rolls":
            out.append(c)
    return out


func _inside(child: Control, parent: Control) -> bool:
    var cr := child.get_global_rect()
    var pr := parent.get_global_rect()
    return cr.position.x >= pr.position.x - 1.0 and cr.end.x <= pr.end.x + 1.0 \
        and cr.position.y >= pr.position.y - 1.0 and cr.end.y <= pr.end.y + 1.0


func _run() -> void:
    print("== TableSession Suite ==")
    _autoload("SaveStore", "res://scripts/core/save_store.gd")
    gs = _autoload("GameState", "res://scripts/autoload/game_state.gd")
    _autoload("SaveManager", "res://scripts/autoload/save_manager.gd")
    var net = _autoload("NetSession", "res://networking/net_session.gd")
    _autoload("NetworkManager", "res://scripts/autoload/network_manager.gd")

    # --- Wire payload secrecy (the exact dict players receive for a hidden roll) ---
    var wire: Dictionary = NetSessionScript.make_hidden_roll_toast()
    _check(str(wire["kind"]) == "gm_hidden" and str(wire["display"]) == "DM rolled", "Hidden roll wire toast says 'DM rolled' (kind gm_hidden)")
    _check(wire["total"] == null and wire["rolls_shown"] == null and wire["breakdown"] == null and wire["expr_public"] == null,
        "Hidden roll wire toast leaks NO total / rolls / breakdown / expression")

    # --- GM session ---
    var err = net.host_room("TestGM", "Table Test", 7777)
    _check(err == OK and net.role == "gm", "GM hosts a LAN room through the NetworkManager-facing NetSession")
    await process_frame
    _check(gs.is_gm() and gs.room_code.find(str(net.short_code)) >= 0 and gs.room_code.find(str(net.room_code)) >= 0,
        "GameState mirrors GM role + short code + 8-char join code")

    # Phone-portrait logical size (strictest case; wider windows only give more room).
    root.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
    root.content_scale_size = Vector2i(720, 1280)
    root.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_KEEP
    await process_frame
    var packed := load(TS_SCENE) as PackedScene
    _check(packed != null, "TableSession.tscn loads")
    var ts = packed.instantiate()
    root.add_child(ts)
    for i in range(4):
        await process_frame

    var export_names := ["label_room_code", "label_role", "btn_pause_resume", "btn_combat_toggle", "btn_toggle_chronicle",
        "btn_leave_session", "paused_banner", "btn_floating_dice", "dice_select", "btn_hidden_dm_roll", "btn_mic_toggle",
        "roll_toast", "label_roll_toast", "chronicle_console", "filter_dropdown", "log_text", "input_narration",
        "btn_send_log", "map_snapshot_label"]
    var unbound: Array = []
    for n in export_names:
        if ts.get(n) == null:
            unbound.append(n)
    _check(unbound.is_empty(), "All 19 scene exports bound (unbound: %s)" % str(unbound))

    _check(ts.label_room_code.text.find(str(net.short_code)) >= 0, "Room code label shows the table code (%s)" % str(net.short_code))
    _check(ts.label_role.text == "Dungeon Master", "GM role label")
    _check(ts.btn_pause_resume.visible and ts.btn_combat_toggle.visible and ts.btn_hidden_dm_roll.visible, "GM-only controls visible to GM")
    _check(ts.dice_select.item_count == 7 and ts.dice_select.get_item_text(6) == "d100", "Dice selector offers d4/d6/d8/d10/d12/d20/d100")

    # Pause / resume
    ts.btn_pause_resume.pressed.emit()
    await process_frame
    _check(net.paused and bool((net.campaign_state["rules"] as Dictionary)["paused"]) and gs.is_paused, "Pause: authoritative CampaignState.rules.paused + GameState updated")
    _check(ts.btn_pause_resume.text == "Resume" and not ts.paused_banner.visible, "Pause: GM button flips to Resume; GM never sees the blocking banner")
    ts.btn_pause_resume.pressed.emit()
    await process_frame
    _check(not net.paused and not gs.is_paused and ts.btn_pause_resume.text == "Pause", "Resume restores unpaused state")

    # Hidden DM roll
    var before := _gm_only_rolls(net).size()
    ts.btn_hidden_dm_roll.pressed.emit()
    await process_frame
    var hidden_rolls := _gm_only_rolls(net)
    _check(hidden_rolls.size() == before + 1, "Hidden DM roll stored in audience gm_only chronicle")
    var hidden_total = (hidden_rolls.back() as Dictionary)["payload"].get("total", null)
    _check(typeof(hidden_total) == TYPE_INT, "GM-only chronicle keeps the real total (%s)" % str(hidden_total))
    _check(ts.roll_toast.visible and ts.label_roll_toast.text.find(str(hidden_total)) >= 0, "GM's own toast shows the true value")

    # Combat toggle
    ts.btn_combat_toggle.pressed.emit()
    await process_frame
    _check(bool((net.campaign_state["session_meta"] as Dictionary)["combat_mode"]) and gs.combat_mode and ts.btn_combat_toggle.text == "End Combat",
        "Combat toggle: CampaignState.combat_mode + GameState + button label")
    ts.btn_combat_toggle.pressed.emit()
    await process_frame
    _check(not gs.combat_mode and ts.btn_combat_toggle.text == "Start Combat", "Combat ends and label resets")

    # Public GM roll lands in the public chronicle
    ts.btn_floating_dice.pressed.emit()
    await process_frame

    # Chronicle console: toggle, BBCode escaping, filtering, gm_only tag
    _check(not ts.chronicle_console.visible, "Chronicle Console starts collapsed")
    ts.btn_toggle_chronicle.pressed.emit()
    _check(ts.chronicle_console.visible, "Chronicle Console toggles open (translucent drawer)")
    net.gm_post_chronicle("story", "all", "[url=evil]click[/url] and [b]bold[/b]")
    await process_frame
    var parsed: String = ts.log_text.get_parsed_text()
    _check(parsed.find("[url=evil]click[/url]") >= 0, "Chronicle escapes BBCode: injected [url]/[b] tags render as literal text")
    _check(parsed.find("[GM only]") >= 0 and parsed.find("Secret check") >= 0, "GM sees the gm_only secret roll tagged [GM only]")
    ts.filter_dropdown.select(2)
    ts.filter_dropdown.item_selected.emit(2)
    var rolls_only: String = ts.log_text.get_parsed_text()
    _check(rolls_only.find("[url=evil]") < 0 and rolls_only.find("rolled") >= 0, "Rolls filter hides story narration and keeps roll lines")

    # Projected-state panel (GM sees hidden entity flagged; never sent to players)
    var snap_txt: String = ts.map_snapshot_label.get_parsed_text()
    _check(snap_txt.find("HIDDEN from players") >= 0 and snap_txt.find("Preloaded maps held privately: 3") >= 0, "GM state panel flags the hidden entity and 3 private preloaded maps")

    # Layout (programmatic, mobile portrait 720x1280): flow rows wrap, nothing overflows its row.
    var bad: Array = []
    for bar in [ts.get_node("TopBar"), ts.get_node("FloatingControls")]:
        for ch in bar.get_children():
            if ch is Control and (ch as Control).visible and not _inside(ch, bar):
                bad.append("%s in %s" % [ch.name, bar.name])
    _check(is_equal_approx(ts.size.x, 720.0) and is_equal_approx(ts.size.y, 1280.0) and bad.is_empty(), "Layout %s: TopBar + FloatingControls wrap inside their rows (overflow: %s)" % [str(ts.size), str(bad)])
    _check(ts.get_node("ChronicleConsole").get_global_rect().end.y <= ts.get_node("FloatingControls").get_global_rect().position.y + 1.0,
        "Layout: open Chronicle drawer sits above the floating dice controls")
    _check(ts.get_node("TopBar").get_global_rect().end.y <= ts.get_node("MapViewport").get_global_rect().position.y + 1.0,
        "Layout: top bar does not overlap the map/state viewport")

    ts.queue_free()
    await process_frame
    net.leave_room(true)
    await process_frame

    # --- Player-mode UI locks (no network needed: UI contract) ---
    gs.set_role(2)
    gs.room_code = "CRYP-74"
    var pts = packed.instantiate()
    root.add_child(pts)
    for i in range(3):
        await process_frame
    _check(pts.label_role.text.begins_with("Player"), "Player role label")
    _check(not pts.btn_pause_resume.visible and not pts.btn_combat_toggle.visible and not pts.btn_hidden_dm_roll.visible,
        "Player cannot see Pause / Combat / Hidden DM Roll controls")
    _check(not pts.paused_banner.visible and not pts.btn_floating_dice.disabled, "Unpaused: no banner, dice enabled")
    gs.set_paused(true)
    await process_frame
    _check(pts.paused_banner.visible, "Paused: players get the blocking PAUSED banner")
    _check(pts.btn_floating_dice.disabled and pts.dice_select.disabled and pts.btn_send_log.disabled and not pts.input_narration.editable,
        "Paused: dice, die selector, chat send and narration input are locked for players")
    gs.set_paused(false)
    await process_frame
    _check(not pts.paused_banner.visible and not pts.btn_floating_dice.disabled and pts.btn_send_log.disabled == false, "Resume unlocks player actions")
    pts.queue_free()
    await process_frame
    gs.set_role(0)

    print("== Result: %d passed, %d failed ==" % [_passed, _failed])
    quit(1 if _failed > 0 else 0)
