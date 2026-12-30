# TableChronicle — Godot 4 Project (Phase 1)

Offline-first, LAN-multiplayer companion for **D&D 5e (2024 rules)**. One Godot 4 GDScript codebase targeting **Android APK (host & player)** and **HTML5/Web phone & PC browsers (player clients joining LAN rooms)**.

**Phase 1 + Phase 2 validation engine.** Included:
1. **Main Menu with EXACTLY 5 buttons** on a parchment-and-gold theme: full-screen `res://assets/images/ui/ui_bg_main_menu.webp` background, `ui_panel_parchment.png` vellum panel (48px margins) framed by `ui_frame_gold_ornate.png` (48px outer ring), buttons `ui_btn_oxblood_normal.png` (32px margins), Cinzel & EB Garamond `.ttf` fonts in `res://assets/fonts/`. **No scenario list on the home screen.**
2. **Local LAN Create / Join room proof-of-concept** over `WebSocketMultiplayerPeer` (`ws://` on local Wi-Fi or Android hotspot — zero accounts, zero internet servers) with shareable 8-character room codes (`XXXX-XXXX`) that encode IPv4 + port slot + CRC-5 locally so **browser clients can join by code without UDP discovery**.
3. **Working local JSON persistence + checksummed export/import proof** on `user://save_data/` (`SaveStore`), plus full offline data schemas and secrecy design.
3b. **Phase 2 character validation engine**: pure `CharacterValidator` (2024 ability/proficiency/feat/spell/inventory rules), explicit equipment slot conflict resolver, `rules_meta` from `data/rules_2024/*.json`, Homebrew Override confirmation flow writing `homebrew_violations_ack`, unsaved-changes exit guard, and the working `scenes/character/character_creator` harness screen behind Main Menu button 3. See `docs/PHASE2_CHARACTER_VALIDATION.md`.
4. **`ASSET_LIST.md` + `assets/asset_manifest.json`** following your curated spec: 20 core image paths across `ui/`, `maps/dungeon/`, `tokens/` (12 already on disk, 8 placeholders with full prompts — 14 of your prompts verbatim + 6 prompts added for rows that lacked one) plus 5 ACE-Step ambience prompts verbatim and all 22 SFX names at `44.1 kHz` Vorbis.

> Graphics and audio rule: UI graphics load via `StyleBoxTexture`/`TextureRect` from external PNGs under `res://assets/images/`, and fonts from external `.ttf` files. No UI art is drawn procedurally, no emoji are used. Audio must be real `.ogg`/`.wav` files under `res://assets/audio/` — `.ogg` slots are placeholders only (see `assets/audio/README.md`), never synthesized by code. Check `ResourceLoader.exists(path)` before loading placeholder assets.

---

## Folder Structure

```text
godot/                                # This folder IS the Godot project root (open in Godot 4.3+; verified on 4.4.1)
├── project.godot                     # Main scene, NetSession & SaveStore autoloads, GL Compatibility renderer, touch stretch
├── export_presets.cfg                # Android (INTERNET etc.) and Web (thread_support=false) presets -> ../builds/
├── ASSET_LIST.md                     # Curated manifest: 20 core images (12 included, 8 placeholders) + 27 .ogg placeholders with verbatim prompts
├── CREDITS.md                        # Included PNG provenance + SIL OFL 1.1 font credits
├── scenes/
│   ├── main_menu/                     # Shipped Phase 1 main scene (5 exact buttons, headless-asserted)
│   │   ├── main_menu.tscn
│   │   └── main_menu.gd
│   ├── room/                          # LAN room lobby / join (entered only via Menu buttons 1 or 2)
│   │   ├── room.tscn
│   │   └── room.gd
│   ├── character/                     # Phase 2 Character Creator (live validation harness)
│       ├── character_creator.tscn
│       └── character_creator.gd
│   └── table/                         # Live Table Session (GM/player HUD, pause lock, hidden rolls, Chronicle console)
│       └── TableSession.tscn
├── scripts/
│   ├── autoload/                      # game_state.gd, save_manager.gd, network_manager.gd (facade), audio_manager.gd
│   ├── core/                          # save_store.gd (v1.0.0 .tcjson envelope authority), web_file_bridge.gd
│   ├── rules/                         # character_validator.gd (pure 2024 validator) + rules_meta_2024.gd (data-driven caps)
│   ├── net/                           # lan_projection.gd (map-shaped allowlist projection helper)
│   └── ui/                            # parchment_theme.gd (external PNG nine-patches + Cinzel/EB Garamond), main_menu.gd (Phase 2 scene controller)
├── data/
│   ├── rules_2024/                    # classes_2024.json + backgrounds_2024.json (starter tables — verify vs your PHB 2024)
│   └── scenarios/                     # Phase 3 scenario templates (never listed on Main Menu)
├── networking/
│   ├── net_session.gd                 # Autoload NetSession: WebSocket server/client, RPCs, quarantine, GM-only state
│   ├── room_code.gd                   # Pure codec: IPv4 + port slot + CRC-5 -> XXXX-XXXX (8 Crockford chars)
│   ├── packet_policy.gd               # Allowlist projection builder + recursive forbidden-key guard
│   └── lan_beacon.gd                  # Optional native-only UDP 7788 nearby-room beacons (public lobby hints only)
├── assets/
│   ├── images/                        # ui/, maps/dungeon/, tokens/ — 11 .png (alpha where specced) + 1 .webp, load via res://assets/images/...
│   ├── fonts/                         # Cinzel.ttf, EBGaramond.ttf, EBGaramond-Italic.ttf + OFL license texts
│   ├── audio/                         # Placeholder directories + README + CREDITS.md (drop real .ogg here)
│   │   ├── ambience/  sfx/            # Drop real .ogg files here (5 ambience + 22 SFX paths in ASSET_LIST.md)
│   └── asset_manifest.json            # Machine-readable mirror of ASSET_LIST.md
├── schemas/                           # 9 JSON Schema Draft 2020-12 schemas with x-secrecy annotations (validated offline)
│   ├── character.schema.json          map_state.schema.json          room_private.schema.json
│   ├── player_projection.schema.json  chronicle_summary.schema.json  transcript.schema.json
│   ├── export_bundle.schema.json      net_message.schema.json
├── examples/                          # Valid sample JSON for all 8 schemas + godot_exported_profile.json
├── tools/
│   ├── run_live_lan_test.sh           # Orchestrates 2-process live WebSocket LAN test
│   └── validate_schemas.py            # Offline Draft 2020-12 schema & fixture validator (python3 + jsonschema)
├── tests/
│   ├── test_phase1_scaffold.gd        # 20 headless checks (5 buttons, exact strings, textures, codec, secrecy, hashes)
│   └── test_lan_live.gd               # 2-process live socket test driver
└── docs/
    └── NETWORKING_AND_DATA_SCHEMA.md  # Full networking, secrecy/fog, offline JSON & threat-model design
```

---

## Quick Start (Desktop Editor — to verify locally first)

1. Install **Godot 4.3+ standard edition** (verified and tested in this repository build with **Godot 4.4.1.stable**, GL Compatibility renderer).
2. **Import** this `godot/project.godot` file in Godot Project Manager. First import converts `res://assets/images/*.png` and `.ttf` into Godot resources.
3. Press **F5** (`Main Menu` runs). Touch emulation from mouse is on for desktop testing.
4. **Test LAN on one PC in two instances:** press F5 twice (or run two builds), click `Create a Room (GM)` in one window. On a single PC where loopback (`127.0.0.1`) is returned, the room code `FW00-0082` already encodes `127.0.0.1` — enter it in the second window via `Join a Room (by code)`. Alternatively type `127.0.0.1:7777` into *Manual IP:port fallback*.

---

## Running Automated Tests (Verified Passing)

We ran both suites against official Godot `4.4.1.stable.official` on Linux before packaging:

### A. Scaffold / rules-of-phase tests (19 assertions)
```bash
# From godot/ folder (run --import once first if you deleted .godot import cache)
godot --headless --path . --import
godot --headless --path . -s res://tests/test_phase1_scaffold.gd
```
Result:
```text
== Result: 34 passed, 0 failed ==
```
Checks include: exactly **5** `Button` nodes on Main Menu, all 5 exact strings, all 5 `normal` styleboxes are `StyleBoxTexture` loading from `res://assets/images/*.png`, external fonts from `res://assets/fonts/`, CRC typo rejection, `dm_notes`/`preloaded_maps`/nested secret exclusion, SHA-256 tamper detection, plus Room scene auto-hosting & readable seat-label widths.

### A2. Character validation engine (49 assertions — includes the spec's 8 test functions verbatim)
```bash
godot --headless --path . -s res://tests/test_character_validator.gd
```
Covers point-buy exact-27 & over-budget, standard-array exact set, Background ASI (+2/+1 & +1/+1/+1, disallowed ability), two-handed lock (Greatsword + Kite Shield), dual-wield/Dual Wielder/Light pair, shield & armor proficiency warnings, inventory-first gates, attunement cap, homebrew override + ack records, Wizard cantrip/prepared/spell-level caps, multiclass effective caster level, and the CharacterCreator scene booting headless.

### A3. Table Session (33 assertions incl. 720×1280 layout)
```bash
godot --headless --path . -s res://tests/test_table_session.gd
```
GM/player controls, room code, pause lock, hidden-roll secrecy, BBCode-safe Chronicle, d100 selector, layout fit. See `docs/TABLE_SESSION.md`.

### B. Real two-process live WebSocket LAN test
```bash
# From godot/ folder (uses GODOT env var or "godot" on PATH)
GODOT=godot4 bash tools/run_live_lan_test.sh
```
Verified result:
```text
LAN_CLIENT_WELCOME_CLEAN seats=2
LAN_CLIENT_VERIFIED roundtrip ready=true over WebSocket; 0 secret keys on client
GM_HOST_STILL_HAS_DM_NOTES=true
LAN_HOST_VERIFIED
LIVE TWO-PROCESS LAN WEBSOCKET TEST PASSED
```
(This sandbox only exposed loopback IPv4 so the live test used `FW00-0082` = `127.0.0.1`. On a phone on Wi-Fi or hotspot, `NetSession.get_host_ipv4_candidates()` returns its real `192.168.x.x` interface IP and `room_code` encodes that.)

### C. Full Draft 2020-12 schema validation (offline, 9 schemas)
```bash
pip install jsonschema referencing
python3 tools/validate_schemas.py
```
Verifies all 8 schemas are valid Draft 2020-12, writes 8 sample JSON files into `examples/`, validates them (cross-file `$ref`s resolved from local registry — zero network), validates the real Godot-generated bundle, and proves secret fields are rejected on `PlayerProjection`.

---

## Testing on Real Devices

### Setup 1: Android GM hosts, Android player joins
1. Export Android APK (see below) and install on GM phone. Install on other Android phones too (zero Play Store/account needed).
2. Either everyone joins the same Wi-Fi **or** GM phone enables **Wi-Fi Hotspot** (2.4 GHz band recommended) and players connect to it.
3. GM taps **Create a Room (GM)** on Main Menu. GM lobby shows big room code and `192.168.x.x` / `192.168.43.1` address.
4. Players tap **Join a Room (by code)** and type the 8 characters. Press **Mark Ready** on a player phone — GM seat list updates live. On GM lobby, note that DM notes, preloaded unused maps, hidden creatures, hidden loot and secret-roll fixtures appear in *GM-only on this device* while the shared lobby has none of them.

### Setup 2: Android GM hosts, phone or PC browser joins (HTML5 client)
1. Export **Web** preset (see below) to `../builds/web/` (`index.html` plus `.wasm`, `.pck`, `.js`).
2. On a PC connected to the same Wi-Fi/hotspot, serve those files over **plain `http://`**:
   ```bash
   python3 -m http.server 8080 --bind 0.0.0.0 --directory builds/web
   ```
   - This is a **local static file server** for the browser program only — **not** a multiplayer backend and no room data flows through it. Close it after devices load the page (game packets go straight over WebSocket to the GM phone!).
3. On the phone or PC browser, open `http://<that-PC's-LAN-IP>:8080` (**not `https://` and not `localhost` on another device** — `ws://` connections are blocked from `https://` pages by browsers as mixed content!).
4. In that browser tap **Join a Room (by code)** and enter the GM's 8-character code.
   - Pressing *Create a Room (GM)* inside a browser build intentionally explains that browsers cannot open listening ports (host from the Android APK or a native build).

### Export notes
- **Android:** In Godot editor install Export Templates (`Editor → Manage Export Templates`), install Android SDK / OpenJDK per Godot's standard Android export setup, enable `Internet` permission (already in `export_presets.cfg`), export APK to `../builds/android/tablechronicle.apk`.
- **Web:** Use GL Compatibility (already default in `project.godot`), `variant/thread_support=false` (already set — avoids needing COOP/COEP headers on `python3 -m http.server`), `experimental_virtual_keyboard=true` (helps phone browser soft keyboards appear for room code entry).
