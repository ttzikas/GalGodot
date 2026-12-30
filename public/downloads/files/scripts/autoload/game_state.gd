extends Node
## Autoload GameState — local session role, pause/combat flags, active buffers, dirty guards.

signal role_changed(new_role: String)
signal pause_state_changed(is_paused: bool)
signal active_campaign_changed(campaign: Dictionary)

enum Role { NONE, GM, PLAYER }

var role: Role = Role.NONE
var room_code: String = ""
var local_seat_id: String = ""
var is_paused: bool = false
var combat_mode: bool = false
var active_campaign: Dictionary = {}
var draft_character: Dictionary = {}
var has_unsaved_character_edits: bool = false
var transcription_enabled: bool = false
var speech_language: String = "en-US" # e.g. "en-US", "en-GB", "es-ES", "es-MX"


func set_role(new_role: Role) -> void:
    role = new_role
    role_changed.emit(role_name())


func role_name() -> String:
    match role:
        Role.GM:
            return "gm"
        Role.PLAYER:
            return "player"
        _:
            return "none"


func is_gm() -> bool:
    return role == Role.GM


func set_paused(paused: bool) -> void:
    if is_paused == paused:
        return
    is_paused = paused
    pause_state_changed.emit(is_paused)


func set_active_campaign(campaign: Dictionary) -> void:
    active_campaign = campaign.duplicate(true)
    var meta: Dictionary = active_campaign.get("session_meta", {})
    is_paused = str(meta.get("status", "active")) == "paused"
    combat_mode = bool(meta.get("combat_mode", false))
    active_campaign_changed.emit(active_campaign)
