extends Node
## Autoload SaveManager — on-device JSON library (characters / campaigns / chronicles),
## export/import with ID-collision policies (overwrite / fork / skip).
## Works WITH scripts/core/save_store.gd (autoload SaveStore): SaveStore owns the v1.0.0
## envelope (checksum_sha256, app_build, bundle_type gates, migrations); SaveManager owns
## the local library file and merge policies. Exports written here are schema-valid
## .tcjson envelopes (checksum added via SaveStore.make_bundle).

const SCHEMA_VERSION := "1.0.0"
const SAVE_PATH := "user://save_data/library.tcjson"
const EXPORT_DIR := "user://save_data/exports/"


func _ready() -> void:
    DirAccess.make_dir_recursive_absolute("user://save_data")
    DirAccess.make_dir_recursive_absolute(EXPORT_DIR)


func load_local_bundle() -> Dictionary:
    if not FileAccess.file_exists(SAVE_PATH):
        return _empty_bundle()
    var text := FileAccess.get_file_as_string(SAVE_PATH)
    var parsed = JSON.parse_string(text)
    if not (parsed is Dictionary):
        return _empty_bundle()
    return _migrate_bundle(parsed)


func save_local_bundle(bundle: Dictionary) -> bool:
    bundle["schema_version"] = SCHEMA_VERSION
    bundle["updated_at"] = Time.get_datetime_string_from_system(true)
    DirAccess.make_dir_recursive_absolute(SAVE_PATH.get_base_dir())
    var file := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
    if file == null:
        return false
    file.store_string(JSON.stringify(bundle, "\t"))
    return true


## Writes a schema-valid export envelope (.tcjson): checksum_sha256 + app_build +
## bundle_type via SaveStore.make_bundle. Returns "" on failure, path on success.
func export_bundle_to_file(bundle: Dictionary, filename: String = "") -> String:
    DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(EXPORT_DIR))
    var safe_name := filename if filename != "" else "tablechronicle_%d.tcjson" % int(Time.get_unix_time_from_system())
    if not safe_name.ends_with(".tcjson") and not safe_name.ends_with(".json"):
        safe_name += ".tcjson"
    var path := EXPORT_DIR.path_join(safe_name)
    var envelope := SaveStore.make_bundle(str(bundle.get("bundle_type", "campaign_snapshot")), bundle)
    var file := FileAccess.open(path, FileAccess.WRITE)
    if file == null:
        return ""
    file.store_string(JSON.stringify(envelope, "\t"))
    return path


func import_bundle_from_path(path: String, conflict_mode: String = "fork") -> Dictionary:
    if not FileAccess.file_exists(path):
        return {"ok": false, "error": "File not found."}
    var text := FileAccess.get_file_as_string(path)
    var parsed = JSON.parse_string(text)
    if not (parsed is Dictionary):
        return {"ok": false, "error": "Invalid JSON bundle."}
    var raw: Dictionary = parsed
    # Schema-valid envelopes go through SaveStore's gates (checksum/version/bundle_type).
    if raw.has("checksum_sha256") or raw.has("bundle_type"):
        var checked := SaveStore.parse_bundle_text(text)
        if not bool(checked.get("ok", false)):
            return {"ok": false, "error": str(checked.get("error", "Bundle rejected."))}
        raw = checked["bundle"]
    var incoming := _migrate_bundle(raw)
    var current := load_local_bundle()
    _merge_records(current["characters"], incoming.get("characters", []), conflict_mode, "char")
    _merge_records(current["campaigns"], incoming.get("campaigns", []), conflict_mode, "camp")
    _merge_records(current["chronicles"], incoming.get("chronicles", []), conflict_mode, "chron")
    var ok := save_local_bundle(current)
    return {"ok": ok, "bundle": current}


func _merge_records(target: Array, incoming: Array, mode: String, prefix: String) -> void:
    var id_to_idx := {}
    for i in range(target.size()):
        if target[i] is Dictionary:
            id_to_idx[str(target[i].get("id", ""))] = i

    for rec in incoming:
        if not (rec is Dictionary):
            continue
        var copy := (rec as Dictionary).duplicate(true)
        var rec_id := str(copy.get("id", ""))
        if rec_id != "" and id_to_idx.has(rec_id):
            match mode:
                "overwrite":
                    target[id_to_idx[rec_id]] = copy
                "skip":
                    continue
                _:
                    copy["template_source_id"] = rec_id
                    copy["id"] = "%s_copy_%d" % [prefix, Time.get_ticks_usec()]
                    target.append(copy)
        else:
            target.append(rec)


func _migrate_bundle(raw: Dictionary) -> Dictionary:
    var out := raw.duplicate(true)
    if not out.has("characters"):
        out["characters"] = []
    if not out.has("campaigns"):
        out["campaigns"] = []
    if not out.has("chronicles"):
        out["chronicles"] = []
    return out


func _empty_bundle() -> Dictionary:
    return {
        "schema_version": SCHEMA_VERSION,
        "bundle_type": "campaign_snapshot",
        "characters": [],
        "campaigns": [],
        "chronicles": []
    }
