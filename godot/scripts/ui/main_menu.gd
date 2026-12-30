extends Control
## Main Menu controller for TableChronicle (scene-driven Phase 2 layout).
## Enforces the exact main-menu entry points (NO scenario list on home screen),
## local save detection for Continue Last Adventure, and unsaved-work guards.
##
## LAYOUT NOTE: the shipped Phase 1 main scene is scenes/main_menu/main_menu.tscn
## (programmatic parchment UI, 5 exact entries, headless-asserted). This controller
## targets the richer scenes/main/MainMenu.tscn layout below; _change_scene_safe()
## tolerates scenes that are not built yet.

const SCENE_TABLE_SESSION := "res://scenes/table/TableSession.tscn"
const SCENE_CHARACTER_CREATOR := "res://scenes/character/character_creator.tscn"
const SCENE_SAVED_DATA := "res://scenes/shared/SavedDataModal.tscn"
const SCENE_MY_CHARACTERS := "res://scenes/character/MyCharacters.tscn"

## Expected scene nodes (res://scenes/main/MainMenu.tscn):
## MainMenu (Control) [script: scripts/ui/main_menu.gd]
## ├── PrimaryButtons (VBoxContainer)
## │   ├── BtnCreateRoom / BtnJoinRoom / BtnCreateCharacter
## │   ├── BtnSavedData / BtnContinueAdventure / BtnMyCharacters
## ├── JoinRoomModal (AcceptDialog / PanelContainer)
## │   ├── InputRoomCode (LineEdit) · InputHostIp (LineEdit) · BtnConfirmJoin (Button)
## ├── UnsavedChangesDialog (ConfirmationDialog)
## └── StatusLabel (Label)

@export_group("Primary Entry Points")
@export var btn_create_room: Button
@export var btn_join_room: Button
@export var btn_create_character: Button
@export var btn_saved_data: Button
@export var btn_continue_adventure: Button
@export var btn_my_characters: Button

@export_group("Modals & Feedback")
@export var join_room_modal: Control
@export var input_room_code: LineEdit
@export var input_host_ip: LineEdit
@export var btn_confirm_join: Button
@export var btn_cancel_join: Button
@export var unsaved_changes_dialog: ConfirmationDialog
@export var status_label: Label

var _local_bundle: Dictionary = {}
var _pending_navigation: Callable = Callable()


func _ready() -> void:
    _local_bundle = SaveManager.load_local_bundle()
    _configure_buttons()
    _refresh_continue_state()
    if join_room_modal:
        join_room_modal.visible = false
    if unsaved_changes_dialog:
        unsaved_changes_dialog.confirmed.connect(_on_unsaved_discard_confirmed)
        unsaved_changes_dialog.title = "Unsaved Character Progress"
        unsaved_changes_dialog.dialog_text = (
            "You have unsaved character changes. Leaving now will discard them."
        )
        unsaved_changes_dialog.ok_button_text = "Discard & Continue"
        unsaved_changes_dialog.cancel_button_text = "Stay Here"


func _notification(what: int) -> void:
    # Android hardware Back respects the unsaved-changes guard too.
    if what == NOTIFICATION_WM_GO_BACK_REQUEST:
        _guard_unsaved_work(func() -> void: get_tree().quit())


func _configure_buttons() -> void:
    if btn_create_room:
        btn_create_room.text = "Create a Room"
        btn_create_room.pressed.connect(_on_create_room_pressed)

    if btn_join_room:
        btn_join_room.text = "Join a Room"
        btn_join_room.pressed.connect(_on_join_room_pressed)

    if btn_create_character:
        btn_create_character.text = "Create a Character"
        btn_create_character.pressed.connect(_on_create_character_pressed)

    if btn_saved_data:
        btn_saved_data.text = "Saved / Exported Game Data"
        btn_saved_data.pressed.connect(_on_saved_data_pressed)

    if btn_continue_adventure:
        btn_continue_adventure.text = "Continue Last Adventure"
        btn_continue_adventure.pressed.connect(_on_continue_adventure_pressed)

    if btn_my_characters:
        btn_my_characters.text = "My Characters"
        btn_my_characters.pressed.connect(_on_my_characters_pressed)

    if btn_confirm_join:
        btn_confirm_join.pressed.connect(_on_confirm_join_pressed)
    if btn_cancel_join:
        btn_cancel_join.pressed.connect(func() -> void:
            if join_room_modal:
                join_room_modal.visible = false
        )


func _refresh_continue_state() -> void:
    var campaigns: Array = _local_bundle.get("campaigns", [])
    var has_saved := not campaigns.is_empty()
    if btn_continue_adventure:
        btn_continue_adventure.disabled = not has_saved
        btn_continue_adventure.tooltip_text = (
            "Resume your most recent local adventure."
            if has_saved
            else "No saved adventure on this device yet."
        )

    var chars: Array = _local_bundle.get("characters", [])
    if btn_my_characters:
        btn_my_characters.text = "My Characters (%d)" % chars.size() if not chars.is_empty() else "My Characters"


func _guard_unsaved_work(next_action: Callable) -> void:
    if GameState.has_unsaved_character_edits and unsaved_changes_dialog:
        _pending_navigation = next_action
        unsaved_changes_dialog.popup_centered()
        return
    next_action.call()


func _on_unsaved_discard_confirmed() -> void:
    GameState.has_unsaved_character_edits = false
    GameState.draft_character = {}
    if _pending_navigation.is_valid():
        var action := _pending_navigation
        _pending_navigation = Callable()
        action.call()


# --- 1. Create a Room (GM) ---
func _on_create_room_pressed() -> void:
    _guard_unsaved_work(func() -> void:
        var room_code := NetworkManager.host_room()
        _set_status("Room created: %s — share this code on the same Wi-Fi/hotspot." % room_code)
        _change_scene_safe(SCENE_TABLE_SESSION)
    )


# --- 2. Join a Room (Player) ---
func _on_join_room_pressed() -> void:
    _guard_unsaved_work(func() -> void:
        if join_room_modal:
            join_room_modal.visible = true
            if input_room_code:
                input_room_code.grab_focus()
        else:
            _set_status("Join modal not assigned.")
    )


func _on_confirm_join_pressed() -> void:
    var code := input_room_code.text.strip_edges().to_upper() if input_room_code else ""
    var host_ip := input_host_ip.text.strip_edges() if input_host_ip else "127.0.0.1"
    if code.length() < 4:
        _set_status("Enter a valid room code (e.g. CRYP-74).")
        return
    if join_room_modal:
        join_room_modal.visible = false
    NetworkManager.join_room(code, host_ip)
    _set_status("Joining room %s..." % code)
    _change_scene_safe(SCENE_TABLE_SESSION)


# --- 3. Create a Character (new / edit / copy as template) ---
func _on_create_character_pressed() -> void:
    _guard_unsaved_work(func() -> void:
        GameState.draft_character = {}
        GameState.has_unsaved_character_edits = false
        _change_scene_safe(SCENE_CHARACTER_CREATOR)
    )


# --- 4. Saved / Exported Game Data ---
func _on_saved_data_pressed() -> void:
    _guard_unsaved_work(func() -> void:
        _change_scene_safe(SCENE_SAVED_DATA)
    )


# --- 5. Continue Last Adventure ---
func _on_continue_adventure_pressed() -> void:
    _guard_unsaved_work(func() -> void:
        var campaigns: Array = _local_bundle.get("campaigns", [])
        if campaigns.is_empty():
            _set_status("No saved adventure found on this device.")
            return
        var latest := campaigns.back() as Dictionary
        GameState.set_active_campaign(latest)
        GameState.set_role(GameState.Role.GM)
        _set_status("Resuming '%s'..." % str(latest.get("session_meta", {}).get("title", "Adventure")))
        _change_scene_safe(SCENE_TABLE_SESSION)
    )


# --- My Characters Library ---
func _on_my_characters_pressed() -> void:
    _guard_unsaved_work(func() -> void:
        _change_scene_safe(SCENE_MY_CHARACTERS)
    )


func _change_scene_safe(scene_path: String) -> void:
    if not ResourceLoader.exists(scene_path):
        _set_status("Scene not built yet: %s" % scene_path)
        return
    get_tree().change_scene_to_file(scene_path)


func _set_status(msg: String) -> void:
    if status_label:
        status_label.text = msg
    print("[MainMenu] %s" % msg)
