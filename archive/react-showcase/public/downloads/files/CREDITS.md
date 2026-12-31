# TableChronicle — Included Asset & Font Credits (Aligned with ASSET_LIST.md v2)

## 12 Included External Image Files (in `res://assets/images/` — exact paths from ASSET_LIST.md Sections 1–3)

Every file below exists on disk at its exact `ASSET_LIST.md` path with exact listed pixel size (verified with Pillow) and loads in Godot via `load("res://assets/images/...")`. They were produced locally for this project from real AI-painted concept art (painterly tavern table, parchment, flagstone, water, oak door, miniature figurine, bone d20) using crops, material color mapping, U2Net ONNX background segmentation and bevel normal-map lighting — no runtime procedural drawing is used.

| File (`res://assets/images/...`) | Size / Format | How this starter file was made | Notes |
|---|---|---|---|
| `ui/ui_bg_main_menu.webp` | 1920×1080 `.webp` (q88) | Composed from real painted dark oak tabletop texture and painted candlelit still-life (map scroll, brass compass, wax seals, lantern, bone dice, quill) with feathered edge blend & soft vignette | Matches "warm candlelight table" mood; regenerate with your exact ASSET_LIST prompt anytime for a pure single-render illustration |
| `ui/ui_panel_parchment.png` | 512×512 `.png` | Clean center vellum crop of painted parchment with gentle edge stain inside outer 44px (inside 48px NinePatch margins) | `StyleBoxTexture` margins 48px |
| `ui/ui_frame_gold_ornate.png` | 512×512 `.png` RGBA | Smooth antique brushed-gold bevelled frame with dark iron outer band & hairline groove, true alpha inner hole and outer corners | Inner hole `(256,256)` alpha = 0; 48px solid ring fits `patch_margin_* = 48` exactly |
| `ui/ui_btn_oxblood_normal.png` | 512×160 `.png` RGBA | Oxblood leather grain (mapped from parchment fiber) with antique gold bevels & corner rivets, alpha outside rounded corners | `texture_margin_* = 32` |
| `ui/ui_btn_iron_normal.png` | 512×160 `.png` RGBA | Brushed forged-iron grain body with bronze edge trim & bronze corner studs, alpha outside rounded corners | `texture_margin_* = 32`; used on `IronButton` variation |
| `ui/ui_icon_d20_gold.png` | 256×256 `.png` RGBA | Real painted polyhedral bone d20 cut out from our painted dice art via U2Net segmentation, warm gold tone | **Starter note:** painted face numerals exist on this die (e.g. `20`); use your ASSET_LIST prompt when regenerating a numeral-free filigree icon |
| `maps/dungeon/tile_dungeon_floor_stone.png` | 512×512 `.png` | Painted flagstone texture (2× resolution for `256×256` px per 5-ft cell) | Tiled at 256×256 logical px/cell in map preview |
| `maps/dungeon/tile_dungeon_floor_moss.png` | 512×512 `.png` | Moss-blended variant of painted flagstone & mossy rubble texture with tile-wrapped soft moss mask | Difficult terrain / damp stone floor — starter derivative of painted art; replace with pure generated moss art from prompt if desired |
| `maps/dungeon/tile_dungeon_wall_masonry.png` | 512×512 `.png` | Painted granite ashlar masonry wall block texture | Scales to 256×256 cells |
| `maps/dungeon/tile_dungeon_water_shallow.png` | 512×512 `.png` | Painted subterranean water ripples texture (brightness lifted slightly for shallow water readability) | Animate via shader UV offset on this PNG |
| `maps/dungeon/prop_door_iron_wood.png` | 256×256 `.png` RGBA | Clean crop of the oak door leaf with forged iron bands & ring handle from painted top-down door art, placed on 256×256 transparent canvas | Place at doorway cell center on map |
| `tokens/mini_fighter_painted.png` | 256×256 `.png` RGBA | Hand-painted chainmail fighter miniature figurine (longsword, shield, tabard, round bevelled slate base) cut out cleanly via U2Net ONNX | True alpha around figurine and base — sits directly on textured dungeon tiles |

### Not yet on disk (intentional Placeholders with prompts in `ASSET_LIST.md`)
- Images (8 core placeholders): `ui/ui_icon_mic_brass.png`, `maps/dungeon/prop_stairs_stone_down.png`, `maps/dungeon/prop_brazier_lit.png`, `maps/dungeon/prop_rubble_pile.png`, `maps/dungeon/prop_chest_wood_iron.png`, `tokens/base_humanoid_portrait.png`, `tokens/mini_goblin_raider.png`, `tokens/mini_skeleton_warrior.png` (plus 5 optional `tokens/overlays/` companion placeholders).
- Audio (27 `.ogg` placeholders): the 5 ambience files in `assets/audio/ambience/` and 22 SFX files in `assets/audio/sfx/` — all specified for `.ogg` Vorbis 44.1 kHz (ambience stereo loops 90–120s q5; SFX 0.5–6s peak `-1 dB` real CC0 foley recordings — never synth beeps).

## Fonts (`res://assets/fonts/` — SIL Open Font License 1.1)

1. **Cinzel** (`Cinzel.ttf`) — Copyright 2020 The Cinzel Project Authors (`https://github.com/NDISCOVER/Cinzel`), SIL OFL 1.1 (`assets/fonts/OFL-Cinzel.txt`).
2. **EB Garamond** (`EBGaramond.ttf`, `EBGaramond-Italic.ttf`) — Copyright 2017 The EB Garamond Project Authors (`https://github.com/octaviopardo/EBGaramond12`), SIL OFL 1.1 (`assets/fonts/OFL-EBGaramond.txt`).
