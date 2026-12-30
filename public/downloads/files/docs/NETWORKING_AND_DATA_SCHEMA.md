# TableChronicle — Networking, Secrecy & Offline Data Design (Protocol v2 · Schema v1.0.0)

Phase 1 scope: architecture + working PoC. Implemented in code today: 5-button parchment Main Menu, LAN room hosting/joining over `WebSocketMultiplayerPeer`, the full v2 envelope handshake (`HELLO_JOIN` → `WELCOME` + `STATE_SNAPSHOT_PLAYER`), intent validation with pause gating, server-RNG rolls incl. hidden GM rolls, seq/resync plumbing, `.tcjson` v1.0.0 export/import with checksums, and JSON Schemas for every Phase 2–5 structure.

Everything runs **offline on local Wi-Fi or a phone hotspot** — zero accounts, zero third-party servers, zero internet calls.

---

## 1. Transport & Platform Reality (one GDScript codebase: Android + HTML5)

Godot 4's default ENet uses UDP, which **browsers cannot open** (and browsers can never listen/host). TableChronicle therefore uses `WebSocketMultiplayerPeer` (`ws://` TCP on LAN) for the room protocol:

| Capability | Android APK | Desktop native | HTML5 phone/PC browser |
|---|---|---|---|
| Host room (listen socket, port 7777) | ✅ `create_server(port, "*")` | ✅ | ❌ sandbox-blocked → clean in-app explanation, user routed to Join |
| Join by code | ✅ | ✅ | ✅ via `ws://` |
| UDP nearby-room beacon (port 7788) | ✅ native only | ✅ | n/a (browsers join via routing code) |

Serve the HTML5 client over **plain `http://`** on LAN (not `https://`, which blocks `ws://` mixed content). `export_presets.cfg` sets `variant/thread_support=false` so a plain static server (`python3 -m http.server`) works without COOP/COEP. The static server serves client program files only — **no room data flows through it**; game packets go straight GM-phone ↔ browser.

**Two room codes, two jobs** (`networking/room_code.gd`):
- **Short table code** `CRYP-74` style (`^[A-Z]{4}-[0-9]{2}$`, consonant alphabet): human-friendly, shown big on the GM screen, advertised by the native UDP beacon (our LAN advertisement mechanism; Godot core has no mDNS/DNS-SD — documented honestly; QR display planned for Phase 2).
- **8-char routing code** `XXXX-XXXX`: Crockford Base32 packing **32-bit IPv4 + 3-bit port slot (7777–7784) + CRC-5** (poly `x^5+x^4+x^2+1`, init `0x1F` — detects 100% of single-character typos, verified 0/248). This is how **browser clients join with zero UDP discovery** — the IP is inside the code. Vectors: `192.168.43.1→R2M2-P088`, `127.0.0.1→FW00-0082`.

Codes are **routing keys, not passwords**. Secrecy never depends on code secrecy — it comes from the server never transmitting GM-only fields (Section 4).

---

## 2. Connection & Handshake (quarantine + peer tokens)

1. GM `host_room()` opens the WebSocket server, generates **both codes**, builds authoritative `CampaignState` in RAM (+ local `.tcjson` backup), starts beacon.
2. Raw sockets land in `_pending_peers` **quarantine**: 0 state packets until a valid `HELLO_JOIN` arrives (10s timeout closes idle sockets).
3. `HELLO_JOIN` = `{protocol: 2, room_code (short), routing_code (8-char), player_name, character_id | create_new, peer_token?, client_platform}`. Server checks protocol, code match (either code, or manual-IP mode), capacity.
4. Server assigns a **session `peer_token`** (16 random bytes, hex) — **in-memory only, never persisted across rooms** — and sends `WELCOME {peer_token, seat_id}` to that peer alone (`audience: "single"`), then `STATE_SNAPSHOT_PLAYER`, then broadcasts refreshed snapshots to other seats. A reconnecting client that presents its token is reattached to the same seat.
5. Roles are fixed by transport: server is `peer_id == 1`; `@rpc("authority")` handlers ignore client invocation; `@rpc("any_peer")` handlers refuse to run unless `role == "gm"`. Identity is **always** `multiplayer.get_remote_sender_id()` — never payload fields.

---

## 3. Message Envelope & Types (implemented in `net_session.gd`)

```json
{ "msg_id": "msg_4419", "seq": 108, "type": "ENTITY_UPSERT", "audience": "players", "timestamp_ms": 1766970540123, "payload": {} }
```

| Direction | Type | Purpose |
|---|---|---|
| Player → GM | `HELLO_JOIN` | Join with codes + name + character (or `create_new`); optional `peer_token` reconnect |
| Player → GM | `INTENT_MOVE` | Requested path squares for the player's own figurine |
| Player → GM | `INTENT_COMBAT_ACTION` | attack / ability / consumable / end-turn request |
| Player → GM | `INTENT_LOOT_ACTION` | pick up / drop / transfer item to player or NPC |
| Player → GM | `INTENT_ROLL` | Dice expression — **rolled on the GM's RNG**, never self-reported |
| Player → GM | `TABLE_TALK` | Chat message → chronicle `table_talk` (audience all) |
| Player → GM | `SET_READY`, `RESYNC_REQUEST` | Lobby readiness; snapshot resync after seq gap |
| GM → Players | `STATE_SNAPSHOT_PLAYER` | Filtered initial/resync state: **active map's projected entities only**, seats, audio config, public chronicle |
| GM → Players | `ENTITY_UPSERT` / `ENTITY_REMOVE` | Add/move/reveal projected entity / hide (hidden ⇒ removed) |
| GM → Players | `MAP_SWITCH` | Live switch to a newly revealed map (projected snapshot + opaque `map_instance_token`) |
| GM → Players | `COMBAT_SYNC` | Initiative list, active turn, round, **pause state** |
| GM → Players | `AUDIO_CUE` | `{cue_id, asset_path: res://assets/audio/…, volume_db}` — bundled asset reference, no file transfer |
| GM → Players | `ROLL_TOAST` | Public roll **or** `{"kind":"gm_hidden","display":"DM rolled","total":null,"breakdown":null}` — no die values |
| GM → Players | `CHRONICLE_APPEND` | Only `audience == "all"` entries |
| GM → Players | `WELCOME`, `JOIN_REJECTED` | Handshake results |

**Action validation (GM before mutation):** every intent is checked on the server — sender owns the referenced seat/figurine, room not `rules.paused` (pause rejects all mutation intents; `TABLE_TALK`/`RESYNC_REQUEST` still pass), `combat_mode` on for combat actions, dice expressions validated (`^[0-9]*d(4|6|8|10|12|20|100)([+-][0-9]+)?$`) and rolled server-side. Phase 1 implements the full plumbing + pause/ownership/combat-mode/expr checks; speed/difficult-terrain/encumbrance math arrive with Phase 3 gameplay on the same validated path.

**Undo & Resync:** every GM mutation increments `seq` and pushes an inverse patch onto `gm_undo_stack` (chronicle removes implemented now; entity inverses with Phase 3). Players track `seq`; a gap triggers `RESYNC_REQUEST` → fresh projected snapshot (implemented & live-tested).

---

## 4. Strict GM-vs-Player Secrecy (allowlist projection)

**Core rule — server-side projection, never client-side hiding.** `PacketPolicy.project_for_player(campaign_state, peer_id, role)` builds each player's DTO from explicit allowlisted fields (`networking/packet_policy.gd`), so newly added GM fields are private by default. `assert_clean_for_player()` then recursively rejects any of 40+ forbidden keys (`gm_only`, `preloaded_maps`, `procedural_seed`, `peer_token_hash`, `stat_block_overrides`, `target_value`, …) at any nesting depth — on send **and** on receipt. Live-tested: poisoned payloads blocked; nested leaks caught.

| Never syncs | Where it lives (GM) | What players get instead |
|---|---|---|
| **Preloaded unused maps (3–4+)** | `CampaignState.preloaded_maps` | Nothing — not names/count/ambience — until `MAP_SWITCH` makes one active, then only its projection under an opaque token |
| **Hidden entities** | `entities[].visibility == "hidden"` | Omitted entirely from snapshots; `ENTITY_REMOVE` emitted on hide. No `{hidden:true}` markers, no positions, no `mini_texture` paths |
| **Creature stats** | `entities[].hp` + `gm_only {notes, secret_hp_override, assigned_loot_ids, stat_block_overrides}` | `public_name`, `size_squares` (1–4), `pos`, `conditions`, **`hp_band` only** (`healthy`/`bloodied`/`critical`/`down`) — never raw hp/AC/stat blocks |
| **Secret "DM rolled" dice** | `chronicle_entries` with `audience: "gm_only"` (full `diceResult` incl. `target_value`) | `ROLL_TOAST {kind:"gm_hidden", display:"DM rolled", total:null, breakdown:null}` — no values, no check purpose |
| **DM notes** | `dm_notes_global`, map `dm_notes`/`gm_title`/`dm_hook_notes` | Per-map `public_title` / `hook_public` only when GM sends |
| **Procedural seed** | `map.generator.procedural_seed` | Never — clients receive explicit terrain cells for explored∪visible squares; even map `width_squares/height_squares` stay GM-side |
| **Undo journal / tokens** | `gm_undo_stack`, `peer_token_hash` | Never; each seat only ever sees its own raw `peer_token` in its own `WELCOME` |
| **Others' character notes** | `character.roleplay.notes/bonds` (`owner_and_gm_only`) | `my_character` is personalized per recipient seat — never broadcast |

Fog of war (Phase 3): GM computes LOS on the 5-ft grid; players receive terrain cells inside `explored_cells ∪ visible_cells` plus the two masks — there is nothing under the fog to inspect because unrevealed tiles were never transmitted.

### Honest threat model
This design stops: normal app use, memory/`player_view` inspection, browser console, local file browsing, payload crafting (sender-id authority), seed/memory map discovery, and sniffing **your own** stream for GM secrets (they never cross the wire in any direction). Plain `ws://` is not radio-encrypted: on open Wi-Fi a packet capture could read *other players' allowed projections* (e.g. their private character notes in transit). Mitigations documented: WPA2/WPA3 or GM hotspot password; optional future `wss://` with per-room self-signed cert fingerprint pinned under the room code.

---

## 5. Local JSON Save & Export — `.tcjson` Envelope v1.0.0

One versioned envelope for on-device saves **and** export/import (`scripts/core/save_store.gd`; schema `export_bundle.schema.json`):

```json
{ "schema_version": "1.0.0", "exported_at": "…Z", "app_build": "godot4-android-0.1.0",
  "bundle_type": "campaign_snapshot", "checksum_sha256": "<64-hex>",
  "characters": [], "campaigns": [], "chronicles": [],
  "audio_manifest": { "packs": ["base_dungeon_v1"], "custom_files": [] } }
```

- **Storage:** `user://save_data/` — `profile.tcjson` (any device), `gm_rooms/<code>.tcjson` (`gm_backup_private`), Phase 2+ `campaigns/<id>/campaign_state.tcjson`, `characters/<id>.tcjson`, `player_cache/` (players cache **projections only**). Atomic writes: `.tmp → .bak → rename`, backup restored on failure.
- **`checksum_sha256`** = SHA-256 of `canonical_json(bundle − checksum_sha256)` (recursively key-sorted). Verified byte-identical between Godot `HashingContext` and Python (incl. non-ASCII).
- **`bundle_type` privacy matrix:** `campaign_snapshot` / `gm_backup_private` contain **every secret** — GM-only, import refused on player devices; `character_export`, `chronicle_export` (audience-all only), `local_profile` are player-shareable.
- **Versioning & migration:** semver gate rejects future **major** versions with a clear "update the app" message; `migrate_save(raw)` runs sequential migrations from the `MIGRATIONS` registry (`"1.0.0" → …`); structure live, first migration ships with v1.1.0.
- **Conflict resolution:** match records by `id` → UI offers **Overwrite / Keep Both (forked `id` + `template_source_id` provenance) / Skip** (`plan_import_conflicts()` + `fork_id()` implemented).
- **`.zip` variant:** `bundle.json` + custom portraits/audio listed in `audio_manifest.custom_files` (`{path, sha256, kind}`), each hash-verified before writing to `user://custom_assets/` (Phase 2).
- Web export additionally prompts a browser download via dynamically-loaded `JavaScriptBridge` bridge (Android builds never parse it); local copy always written regardless.

---

## 6. Schemas (`godot/schemas/`, Draft 2020-12, validated offline)

`character.schema.json` (your Bram-Oakshield-shaped record verbatim: identity/abilities/combat/proficiencies/spellcasting/inventory+`undo_stack`/visuals layers+figurine/roleplay) · `campaign_state.schema.json` (session_meta, preloaded_maps, seats+`peer_token_hash`, entities with visibility & `gm_only` block, `chronicle_entries`, `gm_undo_stack`, rules gate) · `map_state.schema.json` (256px-per-square grid, `fog_mode`, lights, `terrain_layers`, generator seed) · `net_message.schema.json` (envelope + all 18 message payload schemas) · `player_projection.schema.json` (`additionalProperties:false` everywhere) · `chronicle_summary.schema.json` · `transcript.schema.json` · `export_bundle.schema.json`. Tooling: `tools/validate_schemas.py` (offline registry, fixtures in `examples/`, negative secrecy tests).

## 7. Audio & Voice (contracts ready, gameplay deferred)

- Per-map ambience from `map_state.ambience` — only the **active** map's `AUDIO_CUE` reaches players (even filenames of preloaded maps hint at encounters). Client plays only if `ResourceLoader.exists("res://assets/audio/…")`; real `.ogg` Vorbis 44.1 kHz only — never `AudioStreamGenerator`/oscillators/MIDI.
- Voice dictation (EN/ES, all dialects, BCP-47 `^(en|es)(-…)*$`) is **strictly advisory**: transcripts land in GM-local `chronicle_entries` (`table_talk`, `audience: gm_only` until shared); the parser emits suggestion chips (**Apply / Edit / Dismiss**) with `apply_requires_gm_approval: true` — lethal damage, knockouts and hidden reveals never apply without an explicit GM tap. On-device ASR only (offline packs / WASM in-browser) — no audio ever leaves the LAN.

## 8. Verify it yourself

```bash
godot --headless --path . -s res://tests/test_phase1_scaffold.gd   # 34/34 checks
GODOT=godot4 bash tools/run_live_lan_test.sh                       # real 2-process WebSocket v2 roundtrip
python3 tools/validate_schemas.py                                  # 8/8 schemas + fixtures + negative secrecy
```
