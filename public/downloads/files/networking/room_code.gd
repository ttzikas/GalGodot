extends RefCounted
## Pure Phase 1 room-code codec: encodes IPv4 + port slot + CRC-5 into 8 Crockford Base32
## symbols formatted XXXX-XXXX. Because the IPv4 and port are inside the code, browser
## (HTML5) clients can join a LAN room by code with zero UDP broadcast dependency.
##
## Layout (40 bits = 8 x 5-bit Base32 symbols):
##   bits 39..8 : 32-bit IPv4 (big-endian octets)
##   bits 7..5  : 3-bit port slot (port = DEFAULT_PORT + slot, ports 7777..7784)
##   bits 4..0  : CRC-5 over the 35-bit body (poly x^5 + x^4 + x^2 + 1 -> 0x15, init 0x1F)
## A degree-5 CRC detects 100% of burst errors <= 5 bits, i.e. any single mistyped symbol.

const DEFAULT_PORT: int = 7777
const ALPHABET: String = "0123456789ABCDEFGHJKMNPQRSTVWXYZ"

## Short human table codes (e.g. "CRYP-74"): 4 consonants + dash + 2 digits.
## These identify the table for humans / beacons / QR; the 8-char IPv4 routing
## code below remains the zero-config join path for HTML5 browser clients.
const SHORT_CODE_LETTERS: String = "BCDFGHJKLMNPQRSTVWXYZ"


static func generate_short_code(rng: RandomNumberGenerator) -> String:
    var letters := ""
    for i in range(4):
        letters += SHORT_CODE_LETTERS.substr(rng.randi_range(0, SHORT_CODE_LETTERS.length() - 1), 1)
    return "%s-%02d" % [letters, rng.randi_range(0, 99)]


static func is_valid_short_code(text: String) -> bool:
    var s := text.strip_edges().to_upper()
    if s.length() != 7 or s.substr(4, 1) != "-":
        return false
    for i in range(4):
        if SHORT_CODE_LETTERS.find(s.substr(i, 1)) < 0:
            return false
    for i in range(5, 7):
        var ch := s.substr(i, 1)
        if ch < "0" or ch > "9":
            return false
    return true


static func normalize_short_code(text: String) -> String:
    var s := text.strip_edges().to_upper().replace(" ", "")
    if s.length() == 6 and s.find("-") < 0:
        s = s.substr(0, 4) + "-" + s.substr(4)
    return s


static func is_valid_ipv4(ip: String) -> bool:
    var parts := ip.strip_edges().split(".")
    if parts.size() != 4:
        return false
    for part in parts:
        if part.is_empty() or part.length() > 3:
            return false
        for i in range(part.length()):
            var ch := part.substr(i, 1)
            if ch < "0" or ch > "9":
                return false
        var octet := int(part)
        if octet < 0 or octet > 255:
            return false
    return true


static func normalize(code_text: String) -> String:
    var s := code_text.to_upper().replace("-", "").replace(" ", "").replace(".", "")
    # Friendly mistype fixes for Crockford alphabet exclusions.
    s = s.replace("O", "0").replace("I", "1").replace("L", "1")
    return s


static func format_input(raw_text: String) -> String:
    var clean := normalize(raw_text)
    if clean.length() > 8:
        clean = clean.substr(0, 8)
    if clean.length() > 4:
        return clean.substr(0, 4) + "-" + clean.substr(4)
    return clean


static func _crc5(body: int) -> int:
    var rem: int = 0x1F
    for bit_index in range(34, -1, -1):
        var bit: int = (body >> bit_index) & 1
        var top: int = (rem >> 4) & 1
        rem = ((rem << 1) & 0x1F) | bit
        if top == 1:
            rem ^= 0x15
    return rem


static func encode(ip: String, port: int = DEFAULT_PORT) -> String:
    if not is_valid_ipv4(ip):
        return ""
    var slot := port - DEFAULT_PORT
    if slot < 0 or slot > 7:
        return ""
    var parts := ip.strip_edges().split(".")
    var ip_u32: int = (int(parts[0]) << 24) | (int(parts[1]) << 16) | (int(parts[2]) << 8) | int(parts[3])
    var body: int = (ip_u32 << 3) | slot
    var value: int = (body << 5) | _crc5(body)
    var out := ""
    for shift in range(35, -1, -5):
        var idx: int = (value >> shift) & 0x1F
        out += ALPHABET.substr(idx, 1)
    return out.substr(0, 4) + "-" + out.substr(4)


static func decode(code_text: String) -> Dictionary:
    var clean := normalize(code_text)
    if clean.length() != 8:
        return {"ok": false, "ip": "", "port": DEFAULT_PORT, "error": "Room code must have 8 characters (XXXX-XXXX)."}
    var value: int = 0
    for i in range(clean.length()):
        var idx := ALPHABET.find(clean.substr(i, 1))
        if idx < 0:
            return {"ok": false, "ip": "", "port": DEFAULT_PORT, "error": "Room code contains an invalid character."}
        value = (value << 5) | idx
    var body: int = value >> 5
    if (value & 0x1F) != _crc5(body):
        return {"ok": false, "ip": "", "port": DEFAULT_PORT, "error": "Code check failed — re-read the GM's code (CRC mismatch)."}
    var ip_u32: int = (body >> 3) & 0xFFFFFFFF
    var octet_a: int = (ip_u32 >> 24) & 255
    var octet_b: int = (ip_u32 >> 16) & 255
    var octet_c: int = (ip_u32 >> 8) & 255
    var octet_d: int = ip_u32 & 255
    if octet_a == 0 or octet_a >= 224:
        return {"ok": false, "ip": "", "port": DEFAULT_PORT, "error": "Code does not contain a usable LAN IPv4 address."}
    var ip := "%d.%d.%d.%d" % [octet_a, octet_b, octet_c, octet_d]
    var port: int = DEFAULT_PORT + (body & 7)
    return {"ok": true, "ip": ip, "port": port, "error": ""}


## Parses optional manual override "ip", "ip:port", or "ws://ip:port" (for same-PC testing
## with 127.0.0.1 or routers that use non-default ports). Returns {ok, ip, port, error}.
static func parse_manual_address(text: String) -> Dictionary:
    var s := text.strip_edges()
    if s.begins_with("ws://"):
        s = s.substr(5)
    elif s.begins_with("wss://"):
        s = s.substr(6)
    if s.ends_with("/"):
        s = s.substr(0, s.length() - 1)
    var port := DEFAULT_PORT
    var host := s
    var colon := s.find(":")
    if colon >= 0:
        host = s.substr(0, colon)
        var p_str := s.substr(colon + 1)
        if p_str.is_empty():
            return {"ok": false, "ip": "", "port": port, "error": "Missing port after ':'."}
        for i in range(p_str.length()):
            var ch := p_str.substr(i, 1)
            if ch < "0" or ch > "9":
                return {"ok": false, "ip": "", "port": port, "error": "Port must be numeric (1-65535)."}
        port = int(p_str)
    if not is_valid_ipv4(host):
        return {"ok": false, "ip": "", "port": port, "error": "Manual address needs a valid IPv4 (e.g. 192.168.1.50:7777)."}
    if port < 1 or port > 65535:
        return {"ok": false, "ip": "", "port": port, "error": "Port out of range (1-65535)."}
    return {"ok": true, "ip": host, "port": port, "error": ""}
