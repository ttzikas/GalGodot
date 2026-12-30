# TableChronicle — Live Table Session (`scenes/table/TableSession.tscn` + `scripts/ui/table_session.gd`)

The in-room screen for both roles: room code, role, GM pause/resume lock, combat toggle, floating dice (d4–d20 + d100), hidden **“DM rolled”** rolls, the translucent Chronicle Console, and a projected-state panel (Phase 3 drops `MapCanvas.tscn` into the `MapViewport`).

Reach it from the Room lobby (**Enter Table Session**) or from the scene-driven `scripts/ui/main_menu.gd` (Create a Room / Join a Room → `SCENE_TABLE_SESSION`).

## Scene tree (matches the spec; 19 `@export` nodes, all verified bound)
```
TableSession (Control) [table_session.gd]
├── Backdrop (TextureRect)            ui_bg_main_menu.webp (external image)
├── MapViewport (Control)             Phase 3 hosts MapCanvas.tscn here; today: SnapshotPanel/SnapshotLabel
├── TopBar (HFlowContainer)           LabelRoomCode · LabelRole · BtnPauseResume* · BtnCombatToggle* · BtnToggleChronicle · BtnLeaveSession
├── PausedBanner (PanelContainer)     players only, when paused
├── RollToast (PanelContainer)        LabelRollToast
├── ChronicleConsole (PanelContainer) translucent drawer → Layout/{FilterTabs, LogRichText, InputRow/{InputNarration, BtnSendLog}}
└── FloatingControls (HFlowContainer) DiceSelect · BtnFloatingDice · BtnHiddenDmRoll* · BtnMicToggle      (* GM-only)
```
Deliberate deviations: `TopBar`/`FloatingControls` are **HFlowContainer** (not HBox) so they wrap on 720px phones instead of overflowing; `ChronicleConsole` contains a `Layout` VBox (a bare PanelContainer would stack its children); added `DiceSelect` (d4/d6/d8/d10/d12/d20/d100) and the `MapViewport/SnapshotPanel`. If an `@export` is not assigned in the inspector, `_resolve_exports()` binds it from the canonical path.

## Data flow (security first)
`UI → NetworkManager (facade) → NetSession (GM authority, WebSocket)`; `NetworkManager` relays NetSession signals back (`roll_toast_received`, `state_changed`, `chronicle_updated`) and mirrors role / room code / pause / combat into `GameState`.

| Behavior | How it works | Verified by |
|---|---|---|
| **Room code** | GM: `CRYP-74` table code + 8-char join code (`Room BNJP-04 · join FW00-0082`); player: the code used to join | `test_table_session.gd` |
| **Pause / resume lock** | GM button → `NetSession.set_paused()` → authoritative `rules.paused` + `COMBAT_SYNC`; players get a blocking banner and disabled dice / die selector / chat; **the server independently rejects mutation intents while paused** | UI locks: table test · server rejection: **live 2-process test** (intent logged rejected, public roll count unchanged) |
| **Hidden “DM rolled”** | Rolled on the GM RNG; full value in the `gm_only` chronicle; players receive only `NetSession.make_hidden_roll_toast()` = `{kind:"gm_hidden", display:"DM rolled", total:null, rolls_shown:null, breakdown:null, expr_public:null}` | wire-dict unit test + **client received it over a real socket and verified nothing leaked** |
| **Player dice** | Players send `INTENT_ROLL` with the *expression only*; the GM rolls and broadcasts `ROLL_TOAST` (echoed to the roller). Players never self-report totals | live test (`LAN_CLIENT_TOAST public roll total=…`) |
| **Chronicle Console** | Renders from the authoritative source: GM sees everything with `[GM only]` tags, players only the `audience:"all"` entries the GM sent; filters All/Story/Rolls/Combat/Table Talk; all text BBCode-escaped (`[` → `[lb]`) | table test (injected `[url]`/`[b]` stay literal) |
| **Combat toggle** | `NetSession.set_combat_mode()` → round counter + `COMBAT_SYNC` + public chronicle line | table test |

## Changes vs. the supplied script (and why)
1. **Player roll totals are no longer chosen on the client** (`INTENT_ROLL` carried a self-reported total → trivially cheatable). Expression only; the GM rolls.
2. **`NetworkManager.roll_toast_received` is now actually emitted** (it was never wired to the transport) and `host_room()/join_room()` really host/join via `NetSession` instead of only setting `GameState`.
3. **Pause/combat/chronicle go through authoritative GM state** (`NetSession`) rather than mutating a local `GameState.active_campaign` copy that no peer would see.
4. **BBCode injection fix + `bbcode_enabled`** (the original `[b]` markup rendered literally and chat text could inject tags); bracket prefixes use `[lb]`/`[rb]`.
5. **Local chronicle duplicate removed** — it would double-print every player message once the GM echo arrived.
6. `SCENE_MAIN_MENU` falls back to `scenes/main_menu/main_menu.tscn` (the shipped main scene); leaving also tears down the room.
7. HUD buttons use compact vertical padding **in this scene's theme instance only** (Main Menu plaques unchanged) so the two-row top bar fits on a phone.

## Known limits (honest)
- **Mic** toggles state and logs it GM-only; speech capture + the advisory Apply/Edit/Dismiss chips are Phase 5.
- The server still accepts `TABLE_TALK` while paused (so a table can chat during a break), while this UI locks the Send button for players per the supplied design — pick one policy: to lock chat server-side add `TABLE_TALK` to the paused check in `net_session.gd::_c2s_envelope`.
- `MapViewport` shows the projected entity list (GM: hidden ones flagged; player: `hp_band` only) until Phase 3's `MapCanvas`.

## Run
```bash
godot --headless --path . -s res://tests/test_table_session.gd   # 33 checks incl. 720×1280 layout assertions
GODOT=godot4 bash tools/run_live_lan_test.sh                      # adds hidden-toast + paused-intent rejection over sockets
```
