extends Control
## Live Table Session controller for both GM and Player roles.
## Coordinates room code display, pause/resume lock, hidden GM rolls ("DM rolled"),
## floating dice toasts, the translucent Chronicle Console and a projected-state panel.
##
## Data flow (security): UI -> NetworkManager facade -> NetSession (GM authority).
##  - Players NEVER self-report roll totals: they send the dice expression (INTENT_ROLL);
##    the GM rolls on its RNG and broadcasts ROLL_TOAST (echoed back to the roller).
##  - A hidden GM roll is stored in the gm_only chronicle; players receive ONLY
##    NetSession.make_hidden_roll_toast() = {"kind":"gm_hidden","display":"DM rolled","total":null,...}.
##  - The Chronicle renders from the authoritative source (GM: full log w/ audience tags;
##    player: audience-"all" entries the GM sent). User text is BBCode-escaped.

const ThemeScript = preload("res://scripts/ui/parchment_theme.gd")

const SCENE_MAIN_MENU_CANDIDATES := [
    "res://scenes/main/MainMenu.tscn",
    "res://scenes/main_menu/main_menu.tscn"
]
const TOAST_DURATION_SEC := 4.0
const DICE_SIDES := [4, 6, 8, 10, 12, 20, 100]
const FILTER_KEYS := ["all", "story", "rolls", "combat", "table_talk"]

@export_group("Top Bar")
@export var label_room_code: Label
@export var label_role: Label
@export var btn_pause_resume: Button
@export var btn_combat_toggle: Button
@export var btn_toggle_chronicle: Button
@export var btn_leave_session: Button

@export_group("Overlays & Floating Controls")
@export var paused_banner: Control
@export var btn_floating_dice: Button
@export var dice_select: OptionButton
@export var btn_hidden_dm_roll: Button
@export var btn_mic_toggle: Button
@export var roll_toast: Control
@export var label_roll_toast: Label

@export_group("Chronicle Console")
@export var chronicle_console: Control
@export var filter_dropdown: OptionButton
@export var log_text: RichTextLabel
@export var input_narration: LineEdit
@export var btn_send_log: Button

@export_group("Map Viewport (Phase 3 hosts MapCanvas.tscn here)")
@export var map_snapshot_label: RichTextLabel

## Canonical node paths: used when an @export was not assigned in the inspector.
const EXPORT_PATHS := {
    "label_room_code": "TopBar/LabelRoomCode",
    "label_role": "TopBar/LabelRole",
    "btn_pause_resume": "TopBar/BtnPauseResume",
    "btn_combat_toggle": "TopBar/BtnCombatToggle",
    "btn_toggle_chronicle": "TopBar/BtnToggleChronicle",
    "btn_leave_session": "TopBar/BtnLeaveSession",
    "paused_banner": "PausedBanner",
    "btn_floating_dice": "FloatingControls/BtnFloatingDice",
    "dice_select": "FloatingControls/DiceSelect",
    "btn_hidden_dm_roll": "FloatingControls/BtnHiddenDmRoll",
    "btn_mic_toggle": "FloatingControls/BtnMicToggle",
    "roll_toast": "RollToast",
    "label_roll_toast": "RollToast/LabelRollToast",
    "chronicle_console": "ChronicleConsole",
    "filter_dropdown": "ChronicleConsole/Layout/FilterTabs",
    "log_text": "ChronicleConsole/Layout/LogRichText",
    "input_narration": "ChronicleConsole/Layout/InputRow/InputNarration",
    "btn_send_log": "ChronicleConsole/Layout/InputRow/BtnSendLog",
    "map_snapshot_label": "MapViewport/SnapshotPanel/SnapshotLabel"
}

var _active_filter: String = "all"
var _toast_serial: int = 0
var _leaving: bool = false


func _ready() -> void:
    theme = ThemeScript.make_theme()
    _compact_button_padding()
    _resolve_exports()
    _setup_filters()
    _setup_dice_select()
    _connect_signals()
    if log_text:
        log_text.bbcode_enabled = true
    if chronicle_console:
        chronicle_console.visible = false
    if roll_toast:
        roll_toast.visible = false
    if btn_mic_toggle:
        btn_mic_toggle.text = "Mic: OFF"
    _apply_role_visibility()
    _refresh_header()
    _refresh_pause_ui(GameState.is_paused)
    _render_chronicle()
    _render_snapshot()


## HUD density: the Main Menu plaques use generous 18px vertical padding; the table HUD
## needs two compact rows on a 720px-wide phone. Only THIS scene's theme instance changes.
func _compact_button_padding() -> void:
    for type_name in ["Button", "IronButton", "PrimaryButton"]:
        for state in ["normal", "hover", "pressed", "disabled"]:
            var sb := theme.get_stylebox(state, type_name)
            if sb is StyleBoxTexture:
                (sb as StyleBoxTexture).content_margin_top = 6.0
                (sb as StyleBoxTexture).content_margin_bottom = 6.0


func _resolve_exports() -> void:
    for prop in EXPORT_PATHS.keys():
        if get(prop) == null:
            var node := get_node_or_null(NodePath(str(EXPORT_PATHS[prop])))
            if node != null:
                set(prop, node)


func _setup_filters() -> void:
    if not filter_dropdown:
        return
    filter_dropdown.clear()
    filter_dropdown.add_item("All", 0)
    filter_dropdown.add_item("Story", 1)
    filter_dropdown.add_item("Rolls", 2)
    filter_dropdown.add_item("Combat", 3)
    filter_dropdown.add_item("Table Talk", 4)
    filter_dropdown.item_selected.connect(_on_filter_selected)


func _setup_dice_select() -> void:
    if not dice_select:
        return
    dice_select.clear()
    for sides in DICE_SIDES:
        dice_select.add_item("d%d" % sides)
    dice_select.select(DICE_SIDES.find(20))


func _connect_signals() -> void:
    GameState.role_changed.connect(func(_r: String) -> void: _apply_role_visibility())
    GameState.pause_state_changed.connect(_refresh_pause_ui)
    NetworkManager.roll_toast_received.connect(_show_roll_toast)
    NetworkManager.state_changed.connect(_on_net_state_changed)
    NetworkManager.chronicle_updated.connect(_render_chronicle)

    if btn_pause_resume:
        btn_pause_resume.pressed.connect(_on_pause_resume_pressed)
    if btn_combat_toggle:
        btn_combat_toggle.pressed.connect(_on_combat_toggle_pressed)
    if btn_toggle_chronicle:
        btn_toggle_chronicle.pressed.connect(_on_toggle_chronicle_pressed)
    if btn_leave_session:
        btn_leave_session.pressed.connect(_on_leave_session_pressed)
    if btn_floating_dice:
        btn_floating_dice.pressed.connect(_on_floating_dice_pressed)
    if btn_hidden_dm_roll:
        btn_hidden_dm_roll.pressed.connect(_on_hidden_dm_roll_pressed)
    if btn_mic_toggle:
        btn_mic_toggle.pressed.connect(_on_mic_toggle_pressed)
    if btn_send_log:
        btn_send_log.pressed.connect(_on_send_log_pressed)
    if input_narration:
        input_narration.text_submitted.connect(func(_t: String) -> void: _on_send_log_pressed())


func _on_net_state_changed() -> void:
    if GameState.role == GameState.Role.NONE:
        _go_main_menu() # room closed / join failed / GM left
        return
    _apply_role_visibility()
    _refresh_header()
    _refresh_pause_ui(GameState.is_paused)
    _render_snapshot()


func _apply_role_visibility() -> void:
    var is_gm := GameState.is_gm()
    if btn_pause_resume:
        btn_pause_resume.visible = is_gm
    if btn_combat_toggle:
        btn_combat_toggle.visible = is_gm
    if btn_hidden_dm_roll:
        btn_hidden_dm_roll.visible = is_gm
    _refresh_header()


func _refresh_header() -> void:
    if label_room_code:
        var code := GameState.room_code if GameState.room_code != "" else "OFFLINE"
        label_room_code.text = "Room %s" % code
    if label_role:
        if GameState.is_gm():
            label_role.text = "Dungeon Master"
        elif GameState.role == GameState.Role.PLAYER and not NetworkManager.is_in_room():
            label_role.text = "Player · connecting…"
        else:
            label_role.text = "Player"
    if btn_combat_toggle:
        btn_combat_toggle.text = "End Combat" if GameState.combat_mode else "Start Combat"


func _refresh_pause_ui(paused: bool) -> void:
    var is_gm := GameState.is_gm()
    var locked := paused and not is_gm
    if btn_pause_resume:
        btn_pause_resume.text = "Resume" if paused else "Pause"
    if paused_banner:
        # Players see a blocking paused state; the GM can still act freely.
        paused_banner.visible = locked
    if btn_floating_dice:
        btn_floating_dice.disabled = locked
    if dice_select:
        dice_select.disabled = locked
    if btn_send_log:
        btn_send_log.disabled = locked
    if input_narration:
        input_narration.editable = not locked


# --- GM Controls ---------------------------------------------------------------
func _on_pause_resume_pressed() -> void:
    if not GameState.is_gm():
        return
    var next_paused := not GameState.is_paused
    NetworkManager.gm_set_paused(next_paused) # authoritative flag + COMBAT_SYNC; server rejects intents while paused
    NetworkManager.post_chronicle("story", "all", "DM %s the adventure." % ("paused" if next_paused else "resumed"))


func _on_combat_toggle_pressed() -> void:
    if not GameState.is_gm():
        return
    NetworkManager.gm_set_combat(not GameState.combat_mode)


func _on_hidden_dm_roll_pressed() -> void:
    if not GameState.is_gm():
        return
    # Rolled on the GM RNG. The GM sees the true value locally (toast + gm_only chronicle);
    # players receive ONLY {"kind":"gm_hidden","display":"DM rolled","total":null}.
    NetworkManager.gm_hidden_roll("Secret check", "1d20")


# --- Dice, Audio & Voice -------------------------------------------------------
func _selected_expr() -> String:
    var sides := 20
    if dice_select and dice_select.selected >= 0 and dice_select.selected < DICE_SIDES.size():
        sides = int(DICE_SIDES[dice_select.selected])
    return "1d%d" % sides


func _on_floating_dice_pressed() -> void:
    if GameState.is_paused and not GameState.is_gm():
        return
    if GameState.is_gm():
        NetworkManager.gm_public_roll("Table roll", _selected_expr())
    else:
        # Intent only: the GM rolls and the ROLL_TOAST echo shows the result to everyone.
        NetworkManager.player_roll(_selected_expr(), "table roll")


func _on_mic_toggle_pressed() -> void:
    GameState.transcription_enabled = not GameState.transcription_enabled
    if btn_mic_toggle:
        btn_mic_toggle.text = ("Mic: ON (%s)" % GameState.speech_language) if GameState.transcription_enabled else "Mic: OFF"
    # Speech capture/parsing arrives with Phase 5 (advisory chips, GM approval); the toggle
    # state + audit line are real now. Only the GM's chronicle records it.
    NetworkManager.post_chronicle("table_talk", "gm_only", "Voice transcription %s (%s)." % [
        "enabled" if GameState.transcription_enabled else "disabled", GameState.speech_language
    ])


func _toast_text(toast: Dictionary) -> String:
    var kind := str(toast.get("kind", "public"))
    var total = toast.get("total", null)
    if kind == "gm_hidden" or total == null:
        return str(toast.get("display", "DM rolled"))
    if kind == "gm_hidden_local":
        return "%s  [GM eyes only]" % str(toast.get("display", ""))
    var detail := ""
    var rolls = toast.get("rolls_shown", null)
    if rolls is Array and (rolls as Array).size() > 0:
        var parts := PackedStringArray()
        for v in rolls:
            parts.append(str(v))
        detail = "  (%s)" % ", ".join(parts)
    return "%s → %s%s" % [str(toast.get("display", "Roll")), str(total), detail]


func _show_roll_toast(toast: Dictionary) -> void:
    if not roll_toast or not label_roll_toast:
        return
    label_roll_toast.text = _toast_text(toast)
    roll_toast.visible = true
    _toast_serial += 1
    var serial := _toast_serial
    get_tree().create_timer(TOAST_DURATION_SEC).timeout.connect(func() -> void:
        if serial == _toast_serial and roll_toast:
            roll_toast.visible = false
    )


# --- Chronicle Console ---------------------------------------------------------
func _on_toggle_chronicle_pressed() -> void:
    if chronicle_console:
        chronicle_console.visible = not chronicle_console.visible


func _on_filter_selected(index: int) -> void:
    _active_filter = FILTER_KEYS[clampi(index, 0, FILTER_KEYS.size() - 1)]
    _render_chronicle()


func _on_send_log_pressed() -> void:
    if not input_narration:
        return
    var text := input_narration.text.strip_edges()
    if text == "":
        return
    if GameState.is_paused and not GameState.is_gm():
        return
    input_narration.text = ""
    if GameState.is_gm():
        NetworkManager.post_chronicle("story", "all", text)
    else:
        NetworkManager.player_talk(text) # TABLE_TALK intent; the echo arrives via CHRONICLE_APPEND


## BBCode-safe: user/NPC text can never inject [url], [img] or other tags.
func _bb_escape(text: String) -> String:
    return text.replace("[", "[lb]")


func _entry_text(entry: Dictionary) -> String:
    var p: Dictionary = entry.get("payload", {}) if entry.get("payload", {}) is Dictionary else {}
    if p.has("expr"):
        var lbl := str(p.get("label", ""))
        return "%s rolled %s = %s%s" % [str(p.get("author", "")), str(p.get("expr", "")), str(p.get("total", "")), (" — " + lbl) if lbl != "" else ""]
    var who := str(p.get("author", ""))
    var body := str(p.get("text", ""))
    return ("%s: %s" % [who, body]) if who != "" else body


func _render_chronicle() -> void:
    if not log_text:
        return
    var lines: Array[String] = []
    for entry in NetworkManager.chronicle_for_viewer():
        if not (entry is Dictionary):
            continue
        var channel := str(entry.get("channel", "story"))
        if _active_filter != "all" and channel != _active_filter:
            continue
        var audience := str(entry.get("audience", "all"))
        if audience == "gm_only" and not GameState.is_gm():
            continue # defense in depth: never render GM-only lines on a player device
        var ts := str(entry.get("timestamp", ""))
        var clock := ts.substr(11, 5) if ts.length() >= 16 else ts
        var prefix := "[lb]GM only[rb]" if audience == "gm_only" else "[lb]%s[rb]" % channel.capitalize()
        lines.append("[b]%s %s[/b] %s" % [clock, prefix, _bb_escape(_entry_text(entry))])
    log_text.text = "\n".join(lines)


# --- Projected state panel (Phase 3 MapCanvas replaces this) ---------------------
func _render_snapshot() -> void:
    if not map_snapshot_label:
        return
    map_snapshot_label.bbcode_enabled = true
    var out: Array[String] = []
    if GameState.is_gm():
        var camp: Dictionary = NetworkManager.gm_campaign()
        var ents: Array = camp.get("entities", []) if camp.get("entities", []) is Array else []
        out.append("[b]GM view[/b] — authoritative CampaignState (never sent as-is)")
        out.append("Preloaded maps held privately: %d" % (camp.get("preloaded_maps", []) as Array).size())
        for e in ents:
            if e is Dictionary:
                var hp: Dictionary = e.get("hp", {}) if e.get("hp", {}) is Dictionary else {}
                var pos: Dictionary = e.get("pos", {}) if e.get("pos", {}) is Dictionary else {}
                var tag := "HIDDEN from players" if str(e.get("visibility", "")) == "hidden" else "visible"
                out.append("• %s (%s) @(%s,%s) — %s · hp %s/%s" % [
                    _bb_escape(str(e.get("public_name", ""))), str(e.get("kind", "")),
                    str(pos.get("x", "?")), str(pos.get("y", "?")), tag,
                    str(hp.get("current", "?")), str(hp.get("max", "?"))])
    elif GameState.role == GameState.Role.PLAYER:
        var snap: Dictionary = NetworkManager.player_snapshot()
        out.append("[b]Player view[/b] — projected snapshot only")
        for e in (snap.get("entities", []) as Array):
            if e is Dictionary:
                var pos: Dictionary = e.get("pos", {}) if e.get("pos", {}) is Dictionary else {}
                out.append("• %s (%s) @(%s,%s) — %s" % [
                    _bb_escape(str(e.get("name", ""))), str(e.get("kind", "")),
                    str(pos.get("x", "?")), str(pos.get("y", "?")), str(e.get("hp_band", "—"))])
        out.append("Hidden entities, preloaded maps, GM notes: not present on this device.")
    else:
        out.append("Not in a room.")
    map_snapshot_label.text = "\n".join(out)


# --- Navigation ----------------------------------------------------------------
func _on_leave_session_pressed() -> void:
    NetworkManager.leave()
    _go_main_menu()


func _go_main_menu() -> void:
    if _leaving or not is_inside_tree():
        return
    _leaving = true
    for path in SCENE_MAIN_MENU_CANDIDATES:
        if ResourceLoader.exists(path):
            get_tree().change_scene_to_file(path)
            return
