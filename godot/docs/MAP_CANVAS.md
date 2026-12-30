# TableChronicle - Map Canvas (`scripts/ui/map_canvas.gd` + `scenes/table/MapCanvas.tscn`)

Phase 3 tactical map view/controller. Renders `DungeonMapGenerator.generate()` output
(runtime shape) inside TableSession's `MapViewport`. Pure view: every edit emits a
signal; the GM authority (NetSession) validates and rebroadcasts. Players should be
fed `LanProjection.project_map_for_players()` output; the GM loads the full map.

## Tools & input
| Tool | GM | Player |
|---|---|---|
| INSPECT | select + drag any entity | select; drag only `kind: player/character` |
| MEASURE | drag a line, live ft label | same |
| PLACE_ENTITY | tap-to-place armed template (hidden flag) | blocked |
| PAINT_TERRAIN | brush stroke, one undo entry + one signal per stroke | blocked |
| REVEAL_FOG | 5x5 reveal, undoable, `fog_revealed` signal | blocked |

Camera: mouse wheel zoom (anchored), middle-drag pan, one-finger pan, **two-finger
pinch zoom + pan** (Android). `input_locked` (pause lock) freezes edits but not the
camera. Emulated events (`device == InputEvent.DEVICE_ID_EMULATION`) are ignored -
project.godot enables both touch/mouse emulation flags, so handling both raw streams
would double every gesture.

## Rules
- **Distance**: 2024 DMG alternating diagonals (5/10/5) by default;
  `distance_mode = CHEBYSHEV` for the simplified every-diagonal-5-ft variant.
  Movement highlight uses the same rule and `combat_movement_limit_ft`.
- **Drops** validate the whole `size_squares` footprint: in bounds, walkable terrain
  (floor/moss/water/door/stairs), and revealed cells for players. Invalid = snap back.
- **Fog** is opaque; unrevealed/VOID cells draw no texture. Player view additionally
  skips hidden entities and entities/highlights on unrevealed cells (defense-in-depth).
- **Undo** (GM only, capped 64): move / place / terrain stroke / reveal, with
  `entity_moved`, `entity_removed`, `terrain_painted`, `undo_applied` re-emissions.
- Placed ids are uniqued (`ent_x`, `ent_x_2`, ...) so undo/hit-testing stay unambiguous.
- Placeholder props (stairs/brazier/chest/rubble) render as rimmed fallback rects;
  textures load only when `ResourceLoader.exists()` (house asset rule).

## Signals
`entity_placed(entity, hidden)` | `entity_moved(id, cell)` | `entity_selected(id)` |
`entity_removed(id)` | `terrain_painted(cells, tile_type)` | `fog_revealed(new_cells)` |
`measurement_updated(start, end, distance_ft)` | `undo_applied(kind)`

## Run
```bash
godot --headless --path . -s res://tests/test_map_canvas.gd
```
