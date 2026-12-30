extends Node
## Optional native-only (Android / desktop) UDP broadcast beacon on LAN UDP port 7788.
## NEVER used for game state and NEVER carries secrets — only public lobby discovery:
## { app, v, room_code, room_name, port, gm_name }.
## HTML5 browsers cannot open UDP sockets, so Web builds never call bind() on this node;
## browser joiners use the self-encoding IPv4 room code (networking/room_code.gd).

signal room_heard(info: Dictionary)

const DISCOVERY_PORT: int = 7788
const APP_TAG: String = "TableChronicle"

var _rx: PacketPeerUDP = null
var _tx: PacketPeerUDP = null
var _hosting: bool = false
var _beacon_payload: Dictionary = {}
var _broadcast_accum: float = 0.0
var _enabled: bool = false


func configure(enable_listener: bool, host_info: Dictionary = {}) -> void:
    if OS.has_feature("web"):
        return
    _enabled = true
    if enable_listener:
        _rx = PacketPeerUDP.new()
        var err := _rx.bind(DISCOVERY_PORT, "0.0.0.0")
        if err != OK:
            _rx = null
    if not host_info.is_empty():
        _hosting = true
        _beacon_payload = host_info.duplicate(true)
        _beacon_payload["app"] = APP_TAG
        _beacon_payload["v"] = 1
        _tx = PacketPeerUDP.new()
        _tx.set_broadcast_enabled(true)
        _tx.set_dest_address("255.255.255.255", DISCOVERY_PORT)


func _process(delta: float) -> void:
    if not _enabled:
        return
    if _hosting and _tx != null:
        _broadcast_accum += delta
        if _broadcast_accum >= 2.0:
            _broadcast_accum = 0.0
            _tx.put_packet(JSON.stringify(_beacon_payload).to_utf8_buffer())
    if _rx != null:
        while _rx.get_available_packet_count() > 0:
            var raw := _rx.get_packet().get_string_from_utf8()
            var sender_ip := _rx.get_packet_ip()
            var parsed = JSON.parse_string(raw)
            if typeof(parsed) != TYPE_DICTIONARY:
                continue
            var d: Dictionary = parsed
            if str(d.get("app", "")) != APP_TAG:
                continue
            room_heard.emit({
                "short_code": str(d.get("short_code", "")),
                "room_code": str(d.get("room_code", "")),
                "room_name": str(d.get("room_name", "TableChronicle Room")),
                "gm_name": str(d.get("gm_name", "Game Master")),
                "ip": sender_ip,
                "port": int(d.get("port", 7777))
            })


func stop() -> void:
    _enabled = false
    _hosting = false
    if _rx != null:
        _rx.close()
        _rx = null
    if _tx != null:
        _tx.close()
        _tx = null
