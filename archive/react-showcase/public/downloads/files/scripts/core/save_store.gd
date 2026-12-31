extends Node
## Autoload SaveStore — Local JSON Save & Export Schema v1.0.0 (.tcjson envelope).
## Single versioned envelope for on-device saves AND export/import bundles:
## {schema_version:"1.0.0", exported_at, app_build, bundle_type, checksum_sha256,
##  characters[], campaigns[], chronicles[], audio_manifest{packs,custom_files}, profile?}
## Checksum = SHA-256 of canonical_json(bundle without checksum_sha256).
## Import pipeline: parse -> schema_version gate (future MAJOR rejected with clear message)
## -> migrate_save(raw) sequential migrations -> checksum verify -> bundle_type privacy
## rules -> conflict resolution by id (Overwrite / Keep Both fork / Skip) in UI.

signal data_changed()

const DATA_DIR: String = "user://save_data"
const PROFILE_PATH: String = DATA_DIR + "/profile.tcjson"
const SCHEMA_VERSION: String = "1.0.0"
const SUPPORTED_SCHEMA_MAJOR: int = 1
const ALLOWED_BUNDLE_TYPES: Array[String] = [
    "campaign_snapshot", "character_export", "chronicle_export", "local_profile", "gm_backup_private"
]
const MAX_IMPORT_BYTES: int = 25 * 1024 * 1024

## Sequential migration registry: "from_version" -> Callable(bundle) -> bundle.
## migrate_save() applies them in order (v1.0.0 -> v1.1.0 -> ...). Empty in Phase 1.
const MIGRATIONS: Dictionary = {}


func _ready() -> void:
    process_mode = Node.PROCESS_MODE_ALWAYS
    DirAccess.make_dir_recursive_absolute(DATA_DIR)


static func now_iso() -> String:
    return Time.get_datetime_string_from_system(true).replace(" ", "T") + "Z"


static func app_build_string() -> String:
    return "godot4-%s-0.1.0" % OS.get_name().to_lower()


static func make_uuid() -> String:
    var rng := RandomNumberGenerator.new()
    rng.randomize()
    var hex_chars := "0123456789abcdef"
    var s := ""
    for i in range(32):
        if i == 12:
            s += "4"
        elif i == 16:
            s += hex_chars.substr(8 + (rng.randi_range(0, 3)), 1)
        else:
            s += hex_chars.substr(rng.randi_range(0, 15), 1)
        if i == 7 or i == 11 or i == 15 or i == 19:
            s += "-"
    return s


## Deterministic JSON with recursively sorted keys so checksums match on any device.
static func canonical_json(value: Variant) -> String:
    if value is Dictionary:
        var dict: Dictionary = value
        var keys := dict.keys()
        keys.sort_custom(func(a, b): return str(a) < str(b))
        var parts := PackedStringArray()
        for k in keys:
            parts.append(JSON.stringify(str(k)) + ":" + canonical_json(dict[k]))
        return "{" + ",".join(parts) + "}"
    if value is Array:
        var arr: Array = value
        var parts := PackedStringArray()
        for item in arr:
            parts.append(canonical_json(item))
        return "[" + ",".join(parts) + "]"
    return JSON.stringify(value)


static func sha256_hex(text: String) -> String:
    var ctx := HashingContext.new()
    ctx.start(HashingContext.HASH_SHA256)
    ctx.update(text.to_utf8_buffer())
    return ctx.finish().hex_encode()


static func checksum_of_bundle(bundle: Dictionary) -> String:
    var copy := bundle.duplicate(true)
    copy.erase("checksum_sha256")
    return sha256_hex(canonical_json(copy))


static func make_bundle(bundle_type: String, data: Dictionary) -> Dictionary:
    var bundle := {
        "schema_version": SCHEMA_VERSION,
        "exported_at": now_iso(),
        "app_build": app_build_string(),
        "bundle_type": bundle_type,
        "characters": data.get("characters", []) if data.get("characters", []) is Array else [],
        "campaigns": data.get("campaigns", []) if data.get("campaigns", []) is Array else [],
        "chronicles": data.get("chronicles", []) if data.get("chronicles", []) is Array else [],
        "audio_manifest": data.get("audio_manifest", {"packs": [], "custom_files": []}) if data.get("audio_manifest", {}) is Dictionary else {"packs": [], "custom_files": []}
    }
    if bundle_type == "local_profile":
        bundle["profile"] = data.get("profile", {})
    bundle["checksum_sha256"] = checksum_of_bundle(bundle)
    return bundle


static func parse_semver(text: String) -> Dictionary:
    var parts := str(text).strip_edges().split(".")
    if parts.size() != 3:
        return {"ok": false}
    for p in parts:
        if str(p).is_empty():
            return {"ok": false}
        for i in range(str(p).length()):
            var ch := str(p).substr(i, 1)
            if ch < "0" or ch > "9":
                return {"ok": false}
    return {"ok": true, "major": int(parts[0]), "minor": int(parts[1]), "patch": int(parts[2])}


## Sequential migrations from bundle's schema_version up to SCHEMA_VERSION.
static func migrate_save(raw: Dictionary) -> Dictionary:
    var version := str(raw.get("schema_version", "1.0.0"))
    var cursor := version
    var guard := 0
    while cursor != SCHEMA_VERSION and guard < 16:
        guard += 1
        if MIGRATIONS.has(cursor):
            var fn: Callable = MIGRATIONS[cursor]
            raw = fn.call(raw)
            cursor = str(raw.get("schema_version", SCHEMA_VERSION))
        else:
            break
    return raw


static func parse_bundle_text(text: String) -> Dictionary:
    var parsed = JSON.parse_string(text)
    if typeof(parsed) != TYPE_DICTIONARY:
        return {"ok": false, "error": "Not valid JSON (or root is not an object).", "bundle": {}}
    var b: Dictionary = parsed
    var ver := parse_semver(b.get("schema_version", ""))
    if not bool(ver.get("ok", false)):
        return {"ok": false, "error": "Missing or malformed schema_version (expected like '1.0.0').", "bundle": {}}
    if int(ver["major"]) > SUPPORTED_SCHEMA_MAJOR:
        return {"ok": false, "error": "This file uses schema v%s from a NEWER TableChronicle (major %d > supported %d). Update the app to open it — older builds must not guess newer fields." % [str(b.get("schema_version")), int(ver["major"]), SUPPORTED_SCHEMA_MAJOR], "bundle": {}}
    if int(ver["major"]) < 1:
        return {"ok": false, "error": "Unsupported legacy schema_version %s." % str(b.get("schema_version")), "bundle": {}}
    b = migrate_save(b)
    var bundle_type := str(b.get("bundle_type", ""))
    if bundle_type not in ALLOWED_BUNDLE_TYPES:
        return {"ok": false, "error": "Unknown bundle_type: '%s'." % bundle_type, "bundle": {}}
    if not str(b.get("checksum_sha256", "")).is_empty():
        var expected := checksum_of_bundle(b)
        if str(b.get("checksum_sha256", "")).to_lower() != expected:
            return {"ok": false, "error": "Integrity check failed: checksum_sha256 does not match contents (file corrupted or hand-edited).", "bundle": {}}
    if bundle_type == "local_profile" and not b.has("profile"):
        return {"ok": false, "error": "local_profile bundle missing 'profile' object.", "bundle": {}}
    return {"ok": true, "error": "", "bundle": b}


static func write_json_atomic(path: String, data: Dictionary) -> Error:
    var base_dir := path.get_base_dir()
    if not base_dir.is_empty():
        DirAccess.make_dir_recursive_absolute(base_dir)
    var tmp_path := path + ".tmp"
    var bak_path := path + ".bak"
    var file := FileAccess.open(tmp_path, FileAccess.WRITE)
    if file == null:
        return FileAccess.get_open_error()
    file.store_string(JSON.stringify(data, "  ", true))
    file.close()
    if FileAccess.file_exists(path):
        DirAccess.rename_absolute(path, bak_path)
    var err := DirAccess.rename_absolute(tmp_path, path)
    if err != OK:
        if FileAccess.file_exists(bak_path):
            DirAccess.rename_absolute(bak_path, path)
        return err
    if FileAccess.file_exists(bak_path):
        DirAccess.remove_absolute(bak_path)
    return OK


static func read_json_file(path: String) -> Dictionary:
    if not FileAccess.file_exists(path):
        return {"ok": false, "error": "File not found: " + path, "bundle": {}}
    if FileAccess.get_file_as_bytes(path).size() > MAX_IMPORT_BYTES:
        return {"ok": false, "error": "File exceeds 25 MB limit.", "bundle": {}}
    return parse_bundle_text(FileAccess.get_file_as_string(path))


## Conflict resolution support: match incoming records by id against existing ids.
## UI offers Overwrite / Keep Both (fork id) / Skip for each conflict.
static func plan_import_conflicts(incoming_records: Array, existing_ids: Array) -> Array:
    var plan: Array = []
    for rec in incoming_records:
        if rec is Dictionary:
            var rid := str(rec.get("id", ""))
            plan.append({"id": rid, "exists": rid in existing_ids, "action": "ask" if rid in existing_ids else "new"})
    return plan


static func fork_id(id: String) -> String:
    var rng := RandomNumberGenerator.new()
    rng.randomize()
    var hex_chars := "0123456789abcdef"
    var suffix := ""
    for i in range(4):
        suffix += hex_chars.substr(rng.randi_range(0, 15), 1)
    return id + "_fork_" + suffix


func load_profile() -> Dictionary:
    var res: Dictionary = read_json_file(PROFILE_PATH)
    if bool(res.get("ok", false)) and str(res["bundle"].get("bundle_type", "")) == "local_profile":
        return _clean_profile(res["bundle"].get("profile", {}))
    return _default_profile()


func _default_profile() -> Dictionary:
    return {
        "display_name": "Player",
        "gm_name": "Game Master",
        "room_name_default": "TableChronicle Room",
        "audio": {"master_volume": 0.8, "muted": false},
        "language": "en",
        "recent_rooms": [],
        "updated_at": now_iso()
    }


func _clean_profile(p: Variant) -> Dictionary:
    var out := _default_profile()
    if not (p is Dictionary):
        return out
    var pd: Dictionary = p
    var dn := str(pd.get("display_name", out["display_name"])).strip_edges()
    var gn := str(pd.get("gm_name", out["gm_name"])).strip_edges()
    out["display_name"] = dn.substr(0, 32) if not dn.is_empty() else "Player"
    out["gm_name"] = gn.substr(0, 32) if not gn.is_empty() else "Game Master"
    var rn := str(pd.get("room_name_default", out["room_name_default"])).strip_edges()
    out["room_name_default"] = rn.substr(0, 48) if not rn.is_empty() else "TableChronicle Room"
    if pd.get("audio") is Dictionary:
        out["audio"]["master_volume"] = clampf(float(pd["audio"].get("master_volume", 0.8)), 0.0, 1.0)
        out["audio"]["muted"] = bool(pd["audio"].get("muted", false))
    out["language"] = str(pd.get("language", "en")).substr(0, 12)
    if pd.get("recent_rooms") is Array:
        var list: Array = []
        for item in (pd["recent_rooms"] as Array).slice(0, 8):
            if item is Dictionary:
                # Never persist GM-private fields in recent history.
                list.append({
                    "room_name": str(item.get("room_name", "")).substr(0, 48),
                    "short_code": str(item.get("short_code", "")).substr(0, 7),
                    "routing_code": str(item.get("routing_code", "")).substr(0, 9),
                    "last_role": str(item.get("last_role", "player")).substr(0, 8),
                    "played_at": str(item.get("played_at", "")).substr(0, 32)
                })
        out["recent_rooms"] = list
    out["updated_at"] = str(pd.get("updated_at", now_iso()))
    return out


func save_profile(profile: Dictionary) -> Error:
    var clean := _clean_profile(profile)
    clean["updated_at"] = now_iso()
    var err := write_json_atomic(PROFILE_PATH, make_bundle("local_profile", {"profile": clean}))
    if err == OK:
        data_changed.emit()
    return err


func update_profile_name(player_name: String) -> void:
    var p := load_profile()
    p["display_name"] = player_name.strip_edges().substr(0, 32)
    save_profile(p)


func remember_room(room_name: String, short_code: String, routing_code: String, role_label: String) -> void:
    var p := load_profile()
    var list: Array = []
    list.append({
        "room_name": room_name, "short_code": short_code, "routing_code": routing_code,
        "last_role": role_label, "played_at": now_iso()
    })
    for old in p["recent_rooms"]:
        if str(old.get("short_code", "")) != short_code and str(old.get("routing_code", "")) != routing_code:
            list.append(old)
            if list.size() >= 8:
                break
    p["recent_rooms"] = list
    save_profile(p)


func export_profile_to_local() -> Dictionary:
    var bundle := make_bundle("local_profile", {"profile": load_profile()})
    var fname := "tablechronicle_profile_%s.tcjson" % Time.get_datetime_string_from_system(false).replace(":", "-").replace(" ", "_")
    var local_path := DATA_DIR + "/exports/" + fname
    var err := write_json_atomic(local_path, bundle)
    if OS.has_feature("web"):
        var bridge = load("res://scripts/core/web_file_bridge.gd")
        bridge.download_text(fname, JSON.stringify(bundle, "  ", true))
    return {"ok": err == OK, "path": local_path, "filename": fname, "bundle": bundle}


## GM-only device backup of authoritative CampaignState (bundle_type gm_backup_private).
## Contains dm notes, preloaded maps and gm_only chronicle — NEVER shared with players.
func export_campaign_local(campaign_state: Dictionary, short_code: String) -> Error:
    var safe_code := short_code.replace("-", "") if short_code != "" else "room"
    var path := "%s/gm_rooms/%s.tcjson" % [DATA_DIR, safe_code]
    return write_json_atomic(path, make_bundle("gm_backup_private", {"campaigns": [campaign_state.duplicate(true)]}))
