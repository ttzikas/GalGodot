# TableChronicle - Scenario Registry (`scripts/map/scenario_registry.gd`)

GM-only catalogue of pre-prepared D&D 5e (2024) adventure themes. Feeds
`DungeonMapGenerator.generate()` and produces schema-valid `MapState v1.0.0` for
`CampaignState.preloaded_maps`.

## Coverage
14 themes covering **all 12** `map_state.schema.json` `scenario_template_id` values.
`sewers` and `mountain_pass` are bonus themes that reuse the `dungeon` and `cave`
map templates (field `map_state_template`).

| id | title | levels | map template | ambience (real slot) |
|---|---|---|---|---|
| `forest` | Whispering Timberland | 1-4 | `forest` | `amb_forest_night` |
| `dungeon` | Sunken Vaults | 1-6 | `dungeon` | `amb_dungeon_deep` |
| `tavern` | The Oxblood Flagon | 1-5 | `tavern` | `amb_tavern_warm` |
| `city` | Lantern Ward | 2-8 | `city` | `amb_tavern_warm` |
| `cave` | Echoing Grotto | 1-7 | `cave` | `amb_dungeon_deep` |
| `castle_keep` | Ironspire Keep | 5-12 | `castle_keep` | `amb_dungeon_deep` |
| `ruins` | Shattered Cloister | 3-9 | `ruins` | `amb_forest_night` |
| `dragon_lair` | Caldera of Cinders | 10-18 | `dragon_lair` | `amb_dragon_lair` |
| `swamp` | Blackwater Fen | 2-7 | `swamp` | `amb_forest_night` |
| `sewers` | The Cistern Underbelly | 1-6 | `dungeon` | `amb_dungeon_deep` |
| `mountain_pass` | Frostfang Switchbacks | 4-10 | `cave` | `amb_forest_night` |
| `wizard_tower` | Orrery of Glass | 7-15 | `wizard_tower` | `amb_dungeon_deep` |
| `crypt` | The Pale Reliquary | 3-10 | `crypt` | `amb_dungeon_deep` |
| `ship_deck` | The Saltmarrow Prize | 2-9 | `ship_deck` | `amb_forest_night` |

Aliases: `castle` -> `castle_keep`, `arcane_sanctum` -> `wizard_tower`.

## Audio reality
`ASSET_LIST.md` defines exactly **5 ambience loops** and **22 SFX**. Every
`ambience_id` / `default_sfx` entry names a real slot; the aspirational loop names
from the first draft are preserved in `ambience_planned` for when those assets are
produced. All audio files are still **placeholders** - `AudioManager` must guard with
`ResourceLoader.exists()`. `combat_ambience_id` is `amb_combat_tense` for every theme
(wire it to `NetSession.set_combat_mode()`).

## Secrecy
`hooks`, `encounters`, `npcs`, `loot_table` are **GM-only**. Use `public_brief()` for
anything player-facing. `build_generator_config()` deliberately carries none of them,
so the generated map dict cannot leak them even before `LanProjection` runs.

## API
- `list_ids()` / `list_for_gm()` - picker rows
- `resolve_id()` / `has_scenario()` - typo detection (returns "" / false)
- `get_scenario()` (deep copy, dungeon fallback) / `get_scenario_strict()` ({} if unknown)
- `schema_template_for()` - the schema enum value a theme renders as
- `public_brief()` - player-safe subset
- `build_generator_config(id, seed=0)` - generator knobs only
- `derive_seed(id, session_seed, index)` / `build_preload_set(ids, session_seed)` - reproducible preloads
- `build_map(id, seed)` -> `{runtime, map_state, config}`
- `apply_loot_tables(map, id)` - writes theme loot into chest `gm_only.assigned_loot_ids`
- `npc_entity_seeds(id)` - MapCanvas placement templates (hidden, no position)
- `validate()` - self-check vs ASSET_LIST + schema; `[]` means healthy

## Preloading 3 maps before a session
```gdscript
var cfgs := ScenarioRegistry.build_preload_set(["tavern", "city", "dungeon"], session_seed)
for cfg in cfgs:
    var built := ScenarioRegistry.build_map(str(cfg["scenario_id"]), int(cfg["seed"]))
    campaign["preloaded_maps"].append(built["map_state"])   # GM-only persistence
    campaign["entities"].append_array(built["runtime"]["entities"])
# keep session_meta.active_map_id on the starting map; players never see the others
```

## Run
```bash
godot --headless --path . -s res://tests/test_scenario_registry.gd
```
