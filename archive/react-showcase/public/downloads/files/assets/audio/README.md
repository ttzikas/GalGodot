# Audio Placeholders (`res://assets/audio/`)

Aligned with **`ASSET_LIST.md` Sections 4 & 5** and the machine-readable `assets/asset_manifest.json`.

**No fake audio files exist here, and no code synthesizes beeps, oscillators or MIDI tones.** All audio in TableChronicle must be real `.ogg` files loaded from `res://assets/audio/...` (`AudioStreamOggVorbis`).

## Format Standards (from ASSET_LIST.md)
- **Container / codec:** `.ogg` Vorbis, **44.1 kHz** sample rate, Vorbis quality **5** (`-q:a 5`).
- **Ambience loops (`res://assets/audio/ambience/`):** Stereo, **60–120 s** (`amb_dungeon_deep`, `amb_tavern_warm`, `amb_forest_night`, `amb_dragon_lair` = `120 s`; `amb_combat_tense` = `90 s`). Trim to a clean zero-crossing and crossfade ends in **Audacity** so the loop wrap is seamless. Export with Vorbis q5.
- **SFX cues (`res://assets/audio/sfx/`):** Mono or Stereo per `ASSET_LIST.md` table (22 exact filenames, all directly in `sfx/`), duration **0.5–6 s**, peak normalized to **`-1 dB`**, **real recordings / CC0 packs** (Freesound CC0 filter, OpenGameArt CC0 — or Sonniss GDC free royalty-free bundles with Sonniss's own license noted). Never synthesized beeps.

## Drop-in & Godot Import Steps
1. Generate with ACE-Step 1.5 using the exact verbatim prompts in Section 4 of `ASSET_LIST.md` (ambience) or collect real CC0 foley recordings for Section 5 (SFX).
2. Convert/export to `.ogg` Vorbis 44.1 kHz (ffmpeg example: `ffmpeg -i input.wav -ar 44100 -ac 2 -c:a libvorbis -q:a 5 amb_dungeon_deep.ogg`).
3. Copy files to the exact paths listed (`assets/audio/ambience/<name>.ogg` and `assets/audio/sfx/<name>.ogg`).
4. Open Godot (`--headless --path . --import` on desktop/CI also works). For loops in `ambience/`: select `.ogg` → **Import** → enable **Loop** (`loop = true`, `loop_offset = 0.0`) → **Reimport**, or set `(stream as AudioStreamOggVorbis).loop = true` when loading in GDScript. (Do not convert loops to MP3 — Vorbis supports seamless loops.)
5. Always guard playback code with `ResourceLoader.exists(path)` and `path.begins_with("res://assets/audio/")` before `load(path)` so ungenerated placeholders stay silent without errors.
6. Run `python3 tools/build_asset_manifest.py` after adding `.ogg` files to refresh `Status` columns in `ASSET_LIST.md` and `asset_manifest.json`, and record sources in `assets/audio/CREDITS.md`.
