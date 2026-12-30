# TableChronicle — Phase 2 Character Validation Engine, Slot Resolver & Homebrew Flow

Implemented & engine-verified this phase: `scripts/rules/character_validator.gd` (pure deterministic validator), `scripts/rules/rules_meta_2024.gd` (2024 class/background data-driven caps), `scripts/net/lan_projection.gd` (map-shaped projection helper), `scenes/character/character_creator.tscn` (working validation harness screen reachable from Main Menu button 3), `schemas/validation_result.schema.json`, and the merged test suite `tests/test_character_validator.gd` (**49 assertions, all passing** on Godot 4.4.1 headless).

---

## 1. Validation Engine Architecture

`CharacterValidator.validate_character(char_data, rules_meta) -> ValidationResult` is a **pure, deterministic** static function — no I/O, no RNG, no autoloads — so it can run anywhere (client inline badges, GM re-validation on seat join, future CI on imported sheets).

It runs whenever:
1. A user changes any choice in Create / Edit / Level-Up (the creator scene re-runs it on every control change → real-time inline badges).
2. A user taps Equip / Use on an inventory item (slot resolver pass).
3. A user taps **Save Character** (blocking gate when `homebrew_enabled == false`).

### Result shape (`schemas/validation_result.schema.json`)
```json
{
  "is_valid": false,
  "can_save": false,
  "homebrew_enabled": false,
  "requires_homebrew_confirmation": false,
  "errors": [{
    "code": "EQUIP_TWO_HANDED_CONFLICT",
    "severity": "blocking",
    "category": "equipment",
    "field": "inventory.equipped_slots",
    "message": "'Greatsword' (Two-Handed) cannot be equipped together with 'Kite Shield'.",
    "rule_ref": "PHB 2024: Weapon Properties (Two-Handed)",
    "suggested_fix": "Unequip 'Kite Shield' or switch to a one-handed weapon."
  }],
  "homebrew_overrides": [],
  "warnings": []
}
```

### `rules_meta` contract (computed by `RulesMeta2024.build_rules_meta(char)`)
| Key | Meaning | Source |
|---|---|---|
| `max_skill_proficiencies` | class skill choices + 2 background skills (+ extras hook) | `classes_2024.json.skill_choices` + backgrounds |
| `max_expertise` | sum of class expertise grants at current levels (Rogue 2@1/4@6, Bard, Ranger…) | `expertise_grants` step tables |
| `cantrip_cap` / `prepared_spell_cap` | per-class caps: known tables (Bard/Sorc/Warlock) or formulas (Cleric/Druid/Wizard `ability mod + level`; Paladin/Ranger `mod + floor(level/2)`) | `cantrips_by_level`, `prepared.mode` |
| `max_spell_level_allowed` | 2024 rule: a spell can't exceed the highest slot level **that class alone** grants | `_progression.full/half/third` |
| `effective_caster_level` | multiclass pool: Full + floor(Half/2) + floor(Third/3); **Warlock pact tracked separately** | class caster kinds (EK/AT count as third) |
| `attunement_limit` | 3 (feature hooks may raise) | constant + extras |
| `has_dual_wielder_feat` | feat detection (string or `{name, tier}` feats) | char feats |

Data tables live in `data/rules_2024/classes_2024.json` + `backgrounds_2024.json` — **starter values, verify against your PHB 2024 copy**; edits need no code changes.

## 2. Core 2024 Rule Checks (all test-verified)

**A. Ability generation** — Standard Array exact-set `[15,14,13,12,10,8]` on `base_scores`; Point Buy base 8–15 with costs `8=0…14=7,15=9`, total ≤ 27; Manual warns (non-blocking) above 20. **Background ASI (2024):** allocations restricted to the background's 3 abilities (`backgrounds_2024.json`), total exactly +3, split +2/+1 or +1/+1/+1 (`BG_ASI_DISALLOWED_ABILITY`, `BG_ASI_INVALID_TOTAL`, `BG_ASI_INVALID_SPLIT`).

**B. Proficiencies, skills, feats** — skill proficiency count vs exact class+background allowance (`SKILL_PROF_CAP_EXCEEDED`); Expertise only for granting classes, capped at feature count (`EXPERTISE_CAP_EXCEEDED`); **Origin feat** from background (tier `origin`, always allowed), **General feats level 4+**, **Epic Boons level 19+** (`FEAT_GENERAL_LEVEL`, `FEAT_EPIC_BOON_LEVEL`); languages default Common + 2.

**C. Spellcasting** — non-casters must have zero class-source cantrips/prepared spells; `source: "feat:magic_initiate"` (or `species:`) spells are exempt (`SPELLCASTING_NOT_ENABLED`); cantrip/prepared caps per class level (`CANTRIP_CAP_EXCEEDED`, `PREPARED_SPELL_CAP_EXCEEDED`); spell-level access per individual class progression (`SPELL_LEVEL_EXCEEDED`); over-expended slots warn.

**D. Inventory & consumables** — inventory-first gate: equipped/used items must exist in `inventory.items[]` with quantity ≥ 1 (`EQUIP_MISSING_FROM_INVENTORY`, `EQUIP_ZERO_QUANTITY`); consumable `Use` decrements quantity, logs to Chronicle, and pushes an inverse patch to `inventory.undo_stack` (schema reserved; UI wiring in creator polish); scroll class-list check flags a warning.

## 3. Equipment Slot Conflict Matrix

Explicit slot model (`inventory.equipped_slots`), not `equipped` booleans:

| Slot | Capacity | Valid categories |
|---|---|---|
| `armor` | 1 | light/medium/heavy_armor (Unarmored if empty) |
| `main_hand` | 1 | weapon_one_handed, weapon_versatile, weapon_two_handed, wand, staff, focus |
| `off_hand` | 1 | weapon_light, weapon_one_handed (w/ Dual Wielder), shield, focus, torch |
| `cloak` `boots` `gloves` `helm` `amulet` | 1 each | matching wearable + wondrous |
| `rings` | 2 | ring |
| `attunement` | 3 global | any `requires_attunement: true` |

**Hard conflict rules (Equip & Save):** Two-Handed Lock occupies both hands → `EQUIP_TWO_HANDED_CONFLICT` (message names both items, spec-exact); shield ≠ dual-wield in off-hand; off-hand weapon requires Light pair **or** Dual Wielder feat → `DUAL_WIELD_INVALID_WEAPONS`; no armor stacking (capacity 1); unproficient armor/shield = **warning only** (`ARMOR_NOT_PROFICIENT` / `SHIELD_NOT_PROFICIENT` — "disadvantage on STR/DEX D20 tests and cannot cast spells"); 4th attunement → `ATTUNEMENT_LIMIT_EXCEEDED`. **Avatar sync rule:** only items passing slot assignment update `visuals.portrait_layers` / the active map figurine.

## 4. Homebrew Override & Save Confirmation Flow

- **Standard mode** (`homebrew_enabled == false`): errors block Save → parchment modal lists violations grouped by category (Abilities / Skills / Feats / Spellcasting / Equipment / Inventory) with Jump-to-Field + Quick Fix hooks and the subtle footer toggle *"Playing with house rules? Enable Homebrew Rules."*
- **Homebrew mode**: violations never hard-block **and never fail silently** — Save opens the confirmation modal with a numbered checklist of every active override; deliberate tap **"Confirm & Save with Homebrew Overrides"** (or Go Back & Fix). On confirm, `build_homebrew_ack_records(overrides, timestamp)` writes `{code, category, field, message, acknowledged_at}` into `character.homebrew_violations_ack[]` so the GM can inspect overrides in Seats / Party Overview.
- **Unsaved-changes exit guard**: leaving Create/Edit/Level-Up with a dirty diff → **Save & Exit / Discard Changes / Keep Editing** (implemented in the creator scene and in `scripts/ui/main_menu.gd`'s `_guard_unsaved_work`, including the Android hardware-back notification).
- Authority note: `homebrew_enabled` lives on the character record per the v1.0.0 schema, but **room-level `rules.homebrew_allowed` (GM-side CampaignState)** is the final gate when the sheet is used in a room — a hand-edited import can't grant itself rule bypasses at the table.

## 5. Architecture Merge Map (this phase)

| Your skeleton | Where it lives now | Status |
|---|---|---|
| `scripts/autoload/game_state.gd` | `res://scripts/autoload/game_state.gd` | Registered autoload, verbatim |
| `scripts/autoload/save_manager.gd` | `res://scripts/autoload/save_manager.gd` | Registered; exports routed through SaveStore's v1.0.0 checksummed `.tcjson` envelope |
| `scripts/autoload/network_manager.gd` | `res://scripts/autoload/network_manager.gd` | Registered facade that **delegates** host/join/pause/combat/rolls/chronicle to `networking/net_session.gd` (live-tested WebSocket v2) and mirrors state into `GameState` — see `docs/TABLE_SESSION.md` |
| `scripts/autoload/audio_manager.gd` | `res://scripts/autoload/audio_manager.gd` | Registered; `.ogg`-only, `ResourceLoader.exists()` guards, `loop = true` on Vorbis |
| `scripts/rules/character_validator.gd` | same path | Verbatim + one fix: expertise cap applies only when `rules_meta` defines `max_expertise` |
| `scripts/net/lan_projection.gd` | same path | Verbatim; complements `packet_policy.gd` (envelope firewall) for map-shaped snapshots |
| `scripts/ui/main_menu.gd` | same path | Scene-driven Phase 2 menu controller (6 entries incl. My Characters shortcut, JoinRoomModal, unsaved guard, Android back); current shipped main scene remains `scenes/main_menu/` (5 exact entries, headless-asserted) until `scenes/main/MainMenu.tscn` is built |
| `data/rules_2024/`, `data/scenarios/` | created | Class/background tables live; scenario templates land in Phase 3 |

`project.godot` autoload order: SaveStore → GameState → SaveManager → NetSession → NetworkManager → AudioManager.

## 6. Verification

```bash
godot --headless --path . -s res://tests/test_character_validator.gd   # 49/49 (incl. your 8 spec test functions verbatim)
godot --headless --path . -s res://tests/test_phase1_scaffold.gd       # 34/34 (menu/room/secrecy/save regressions)
GODOT=godot4 bash tools/run_live_lan_test.sh                            # live two-process v2 protocol
python3 tools/validate_schemas.py                                       # 9/9 schemas incl. validation_result + Bram fixture
```
