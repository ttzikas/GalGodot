extends RefCounted
## Loaded dynamically via load() ONLY when OS.has_feature("web") is true.
## Keeping JavaScriptBridge inside a dynamically loaded file guarantees Android/desktop
## builds never parse JavaScriptBridge (which only exists in Web export templates).

const JsonBridgeFilenameLimit: int = 80


static func download_text(filename: String, text: String, mime: String = "application/json") -> void:
    var safe_name := filename
    if safe_name.length() > JsonBridgeFilenameLimit:
        safe_name = safe_name.substr(0, JsonBridgeFilenameLimit)
    if not safe_name.ends_with(".json"):
        safe_name += ".json"
    JavaScriptBridge.download_buffer(text.to_utf8_buffer(), safe_name, mime)
