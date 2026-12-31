extends Node
## Autoload AudioManager — per-map .ogg ambience loops, master volume/mute,
## GM-broadcast SFX cues. Real external audio files only (res://assets/audio/...),
## guarded by ResourceLoader.exists() so placeholder .ogg paths stay silent.

@onready var ambience_player := AudioStreamPlayer.new()
@onready var sfx_player := AudioStreamPlayer.new()

var master_volume_db: float = 0.0
var muted: bool = false


func _ready() -> void:
    add_child(ambience_player)
    add_child(sfx_player)
    ambience_player.bus = "Master"
    sfx_player.bus = "Master"


func play_ambience(ogg_path: String, volume_db: float = -6.0) -> void:
    if ogg_path == "" or not ogg_path.begins_with("res://assets/audio/") or not ResourceLoader.exists(ogg_path):
        return
    var stream := ResourceLoader.load(ogg_path)
    if stream == null:
        return
    if stream is AudioStreamOggVorbis:
        (stream as AudioStreamOggVorbis).loop = true
    if ambience_player.stream == stream and ambience_player.playing:
        return
    ambience_player.stream = stream
    ambience_player.volume_db = _effective_db(volume_db)
    ambience_player.play()


func play_sfx(ogg_path: String, volume_db: float = 0.0) -> void:
    if ogg_path == "" or not ogg_path.begins_with("res://assets/audio/") or not ResourceLoader.exists(ogg_path):
        return
    var stream := ResourceLoader.load(ogg_path)
    if stream == null:
        return
    sfx_player.stream = stream
    sfx_player.volume_db = _effective_db(volume_db)
    sfx_player.play()


func set_master_volume_db(db: float) -> void:
    master_volume_db = clampf(db, -48.0, 6.0)
    ambience_player.volume_db = _effective_db(-6.0)


func set_muted(is_muted: bool) -> void:
    muted = is_muted
    ambience_player.volume_db = _effective_db(-6.0)


func _effective_db(base_db: float) -> float:
    if muted:
        return -80.0
    return base_db + master_volume_db
