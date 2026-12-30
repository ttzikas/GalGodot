#!/usr/bin/env python3
"""
Offline Draft 2020-12 schema validator + sample fixture generator (protocol v2 / schema v1.0.0).
Dev/CI tool only — the Godot app never requires Python and makes zero network calls.

Usage:  pip install jsonschema referencing
        python3 tools/validate_schemas.py     (from godot/)

Writes valid examples into examples/ and validates them using an in-memory referencing.Registry
backed ONLY by local schemas/*.schema.json files (fully offline). Also validates
examples/godot_exported_profile.json if present (produced by the real Godot SaveStore).
"""
import hashlib
import json
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, ".."))
SCHEMA_DIR = os.path.join(ROOT, "schemas")
EXAMPLE_DIR = os.path.join(ROOT, "examples")

from referencing import Registry, Resource  # noqa: E402
from referencing.jsonschema import DRAFT202012  # noqa: E402
import jsonschema  # noqa: E402

SCHEMA_FILES = {
    "character": "character.schema.json",
    "map_state": "map_state.schema.json",
    "campaign_state": "campaign_state.schema.json",
    "player_projection": "player_projection.schema.json",
    "export_bundle": "export_bundle.schema.json",
    "chronicle_summary": "chronicle_summary.schema.json",
    "transcript": "transcript.schema.json",
    "net_message": "net_message.schema.json",
    "validation_result": "validation_result.schema.json",
}

TS = "2026-12-29T01:00:00Z"


def canonical(v):
    if isinstance(v, dict):
        return "{" + ",".join(json.dumps(str(k), ensure_ascii=False) + ":" + canonical(v[k]) for k in sorted(v, key=str)) + "}"
    if isinstance(v, list):
        return "[" + ",".join(canonical(x) for x in v) + "]"
    return json.dumps(v, ensure_ascii=False)


def fixtures():
    # Character Record — Bram Oakshield (verbatim from the project spec)
    char = {
        "id": "char_9f8a1c", "name": "Bram Oakshield", "player_name": "Alex",
        "template_source_id": None, "rules_edition": "dnd_5e_2024",
        "homebrew_enabled": False, "homebrew_violations_ack": [],
        "identity": {
            "gender": "Male", "species": "Goliath", "lineage_or_ancestry": "Stone Giant",
            "class_levels": [{"class": "Fighter", "subclass": "Battle Master", "level": 3}],
            "background": "Soldier", "xp": 900, "alignment": "Lawful Good"
        },
        "abilities": {
            "method": "point_buy_27",
            "base_scores": {"str": 14, "dex": 12, "con": 14, "int": 10, "wis": 13, "cha": 8},
            "scores": {"str": 16, "dex": 12, "con": 15, "int": 10, "wis": 13, "cha": 8},
            "background_asi": {"allowed_abilities": ["str", "dex", "con"], "allocations": {"str": 2, "con": 1}}
        },
        "combat": {
            "hp": {"current": 28, "max": 28, "temp": 0},
            "hit_dice": [{"die": "d10", "total": 3, "spent": 0}],
            "speed_ft": 35, "inspiration": False, "death_saves": {"successes": 0, "failures": 0},
            "conditions": [], "computed_cache": {"ac": 18, "initiative_bonus": 1, "proficiency_bonus": 2}
        },
        "proficiencies": {
            "armor": ["Light", "Medium", "Heavy", "Shields"], "weapons": ["Simple", "Martial"],
            "tools": ["Gaming Set (Dice)", "Vehicles (Land)"],
            "skills": {"Athletics": "proficient", "Perception": "proficient"},
            "languages": ["Common", "Giant"], "feats": [{"name": "Tavern Brawler", "tier": "origin", "source": "background:Soldier"}]
        },
        "spellcasting": {"enabled": False, "ability": None, "cantrips": [], "prepared_spells": [], "slots": {}},
        "inventory": {
            "encumbrance_enabled": True,
            "coins": {"cp": 12, "sp": 40, "gp": 25, "ep": 0, "pp": 0},
            "items": [{
                "instance_id": "itm_01", "base_item_id": "longsword", "custom_name": "Sun-Etched Longsword",
                "rarity": "uncommon", "quantity": 1, "weight_lb": 3.0, "category": "weapon",
                "equipped": True, "slot": "main_hand",
                "properties_text": "+1 to hit and damage; sheds bright torchlight on command.",
                "stat_modifiers": [
                    {"target": "attack_roll", "scope": "weapon:longsword", "value": 1},
                    {"target": "damage_roll", "scope": "weapon:longsword", "value": 1}
                ]
            }],
            "undo_stack": [],
            "equipped_slots": {"armor": "itm_04", "main_hand": "itm_01"}
        },
        "visuals": {
            "portrait_layers": {
                "body": "base_humanoid_portrait.png", "armor": "armor_chainmail_steel.png",
                "weapon_main": "wpn_longsword_sun.png", "weapon_off": "shd_kite_iron.png"
            },
            "figurine": {"mini_id": "mini_fighter_painted.png", "shape": "round_beveled", "rim_color": "#B8860B", "label": "Bram"}
        },
        "roleplay": {"personality": "", "ideals": "", "bonds": "", "flaws": "", "notes": ""},
        "updated_at": TS
    }

    map_s = {
        "map_id": "map_dungeon_proto_01", "schema_version": "1.0.0", "scenario_template_id": "dungeon",
        "public_title": "Stone Gatehouse", "gm_title": "Goblin ambush — false shrine (UNREVEALED)",
        "level_range": {"min": 1, "max": 3},
        "hook_public": "Smoke rises from the ruined gatehouse at dusk.",
        "dm_hook_notes": "Goblins hide behind pillars; mimic in vault hall.",
        "ambience": {"ambience_id": "amb_dungeon_deep", "volume": 0.7},
        "lighting": {"ambient_darkness": 0.85, "ambient_tint_hex": "#1b2030", "firelight_glow": True},
        "grid": {
            "width_squares": 24, "height_squares": 18, "cell_size_ft": 5, "fog_mode": "fog_of_war",
            "lights": [{"light_id": "l1", "pos": {"x": 6.0, "y": 5.0}, "radius_ft": 30, "color_hex": "#ffb86b", "lit": True}],
            "render_scale_px_per_square": 256
        },
        "generator": {"algorithm_id": "rooms_corridors_loops_v1", "procedural_seed": 90210, "room_count_target": 6, "branch_factor": 2.0, "loop_chance": 0.35, "dead_end_ratio": 0.2},
        "terrain_layers": [{
            "layer_id": "base", "name": "floor",
            "cells": [{"x": 4, "y": 5, "terrain_id": "floor_flagstone", "texture_path": "res://assets/images/maps/dungeon/tile_dungeon_floor_stone.png", "difficult_terrain": False, "blocks_movement": False, "blocks_sight": False}]
        }],
        "dm_notes": "Secret door on north wall.", "updated_at": TS
    }

    campaign = {
        "schema_version": "1.0.0", "campaign_id": "camp_7f2a91",
        "session_meta": {
            "campaign_id": "camp_7f2a91", "title": "Table at the Sunken Gatehouse", "status": "active",
            "active_map_id": "map_dungeon_proto_01", "round_number": 0, "turn_index": 0, "combat_mode": False,
            "audio_state": {"ambience_id": "amb_dungeon_deep", "master_volume": 0.8, "muted": False}
        },
        "preloaded_maps": [map_s],
        "seats": [{
            "seat_id": "seat_3", "peer_id": 2001, "player_name": "Alex", "character_id": "char_9f8a1c",
            "figurine_entity_id": "ent_fig_seat_2001", "connected": True, "ready": True, "peer_token_hash": None
        }],
        "entities": [
            {"entity_id": "ent_o", "kind": "creature", "public_name": "Ogre", "gm_name": None, "visibility": "visible",
             "size_squares": 2, "pos": {"x": 9.0, "y": 9.0}, "conditions": [], "hp": {"current": 29, "max": 59},
             "seat_owner_id": None, "character_id": None, "mini_texture": "tokens/mini_goblin_raider.png",
             "gm_only": {"notes": "", "secret_hp_override": None, "assigned_loot_ids": [], "stat_block_overrides": {}},
             "inventory": []},
            {"entity_id": "ent_g", "kind": "creature", "public_name": "Hooded Figure", "gm_name": "Goblin boss", "visibility": "hidden",
             "size_squares": 1, "pos": {"x": 14.0, "y": 6.0}, "conditions": [], "hp": {"current": 7, "max": 7},
             "seat_owner_id": None, "character_id": None, "mini_texture": None,
             "gm_only": {"notes": "surprise round", "secret_hp_override": None, "assigned_loot_ids": ["loot_1"], "stat_block_overrides": {}},
             "inventory": []}
        ],
        "chronicle_entries": [
            {"id": "chr_a1", "timestamp": TS, "channel": "story", "audience": "all", "payload": {"text": "The party descends."}, "undo_ref_id": None},
            {"id": "chr_b2", "timestamp": TS, "channel": "rolls", "audience": "gm_only", "payload": {"expr": "1d20+4", "total": 23}, "undo_ref_id": None}
        ],
        "gm_undo_stack": [{"seq": 1, "inverse": {"op": "remove_entry", "entry_id": "chr_a1"}}],
        "rules": {"ruleset": "dnd_5e_2024", "homebrew_allowed": False, "paused": False},
        "dm_notes_global": "West brazier is a lever."
    }

    entry_pub = {"id": "chr_a1", "timestamp": TS, "channel": "rolls", "audience": "all",
                 "payload": {"author": "Bram", "expr": "1d20+5", "rolls": [16], "total": 21}}

    projection = {
        "revision": 12,
        "session": {"title": "Table at the Sunken Gatehouse", "status": "active", "active_map_token": "m_tok_7c2e", "round_number": 0,
                    "turn_index": 0, "combat_mode": False, "paused": False,
                    "audio": {"ambience_id": "amb_dungeon_deep", "master_volume": 0.8}},
        "seats": [{"seat_id": "seat_3", "player_name": "Alex", "character_id": "char_9f8a1c", "figurine_entity_id": "ent_fig_seat_2001", "connected": True, "ready": True}],
        "entities": [{"entity_id": "ent_o", "kind": "creature", "name": "Ogre", "size_squares": 2, "pos": {"x": 9.0, "y": 9.0}, "conditions": [], "hp_band": "bloodied", "mini_texture": "tokens/mini_goblin_raider.png"}],
        "chronicle_public": [entry_pub],
        "my_seat_id": "seat_3",
        "my_character": char
    }

    summary = {
        "summary_id": "sum_1", "schema_version": "1.0.0", "campaign_id": "camp_7f2a91", "session_number": 1,
        "title": "GM boss-twist title", "public_title": "The Gatehouse Cleared",
        "started_at": TS, "ended_at": "2026-12-29T03:00:00Z",
        "participants": [{"seat_id": "seat_3", "player_name": "Alex", "character_name": "Bram Oakshield"}],
        "highlights": ["The party broke the gate ambush."],
        "narrative_public": "Bram held the bridge while the goblins fled.",
        "xp_awarded": [{"character_id": "char_9f8a1c", "character_name": "Bram Oakshield", "xp_amount": 200}],
        "loot_gained_public": [{"item_label": "Potion of Healing", "qty": 2, "recipient_name": "Bram Oakshield"}],
        "audio_cues_used": ["res://assets/audio/sfx/sfx_coins_pouch.ogg"],
        "gm_private_notes": "Next session cultists avenge goblins.",
        "linked_map_public_titles": ["Stone Gatehouse"],
        "source_transcript_ids": ["tr_1"], "created_at": TS
    }

    transcript = {
        "transcript_id": "tr_1", "schema_version": "1.0.0", "campaign_id": "camp_7f2a91", "session_id": "sess_1",
        "started_at": TS, "ended_at": "2026-12-29T03:00:00Z", "default_locale": "es-ES",
        "storage_scope": "gm_device_only", "consent_note_acknowledged_at": TS,
        "segments": [{
            "segment_id": "seg_1", "t_start_ms": 1000, "t_end_ms": 4600, "speaker_label": "Marta (GM)",
            "locale": "es-AR", "dialect_note": "Rioplatense Spanish",
            "raw_text": "El goblin te pega y te hace doce puntos de daño.",
            "suggestions": [{
                "suggestion_id": "sg_1", "kind": "damage", "target_hint_label": "Bram", "resolved_entity_id": "ent_fig_seat_2001",
                "expr": None, "flat_amount": 12, "confidence": 0.86, "source_span": "te hace doce puntos de daño",
                "status": "pending", "apply_requires_gm_approval": True,
                "chip_labels": {"apply": "Apply", "edit": "Edit", "dismiss": "Dismiss"},
                "reviewed_by_seat_id": None, "chronicle_entry_id": None
            }],
            "chronicle_entry_id": "chr_tt_9"
        }]
    }

    envelope = {
        "schema_version": "1.0.0", "exported_at": TS, "app_build": "godot4-linux-0.1.0",
        "bundle_type": "campaign_snapshot",
        "characters": [char], "campaigns": [campaign], "chronicles": [summary],
        "audio_manifest": {"packs": ["base_dungeon_v1"], "custom_files": []}
    }
    envelope["checksum_sha256"] = hashlib.sha256(canonical(envelope).encode("utf-8")).hexdigest()

    net_envelope = {
        "msg_id": "msg_4419", "seq": 108, "type": "STATE_SNAPSHOT_PLAYER", "audience": "players",
        "timestamp_ms": 1766970540123,
        "payload": {
            "session": projection["session"], "seats": projection["seats"], "entities": projection["entities"],
            "chronicle_public": [entry_pub], "my_seat_id": "seat_3", "my_character": None
        }
    }

    validation_result = {
        "is_valid": False, "can_save": False, "homebrew_enabled": False, "requires_homebrew_confirmation": False,
        "errors": [{
            "code": "EQUIP_TWO_HANDED_CONFLICT", "severity": "blocking", "category": "equipment",
            "field": "inventory.equipped_slots",
            "message": "Greatsword (Two-Handed) cannot be equipped together with Kite Shield.",
            "rule_ref": "PHB 2024: Weapon Properties (Two-Handed)",
            "suggested_fix": "Unequip Kite Shield or switch to a one-handed weapon."
        }],
        "homebrew_overrides": [],
        "warnings": [{
            "code": "ARMOR_NOT_PROFICIENT", "severity": "warning", "category": "equipment",
            "field": "inventory.equipped_slots.armor",
            "message": "Not proficient with 'Chain Mail'; disadvantage on STR/DEX D20 tests and no spellcasting.",
            "rule_ref": "PHB 2024: Armor Proficiency"
        }]
    }

    return {
        "character": char, "map_state": map_s, "campaign_state": campaign,
        "validation_result": validation_result,
        "player_projection": projection, "export_bundle": envelope, "chronicle_summary": summary,
        "transcript": transcript,
        "net_message": {"__ref__": "#/$defs/envelope", "data": net_envelope},
    }


def main():
    os.makedirs(EXAMPLE_DIR, exist_ok=True)
    resources = []
    for key, fn in SCHEMA_FILES.items():
        with open(os.path.join(SCHEMA_DIR, fn), "r", encoding="utf-8") as f:
            data = json.load(f)
        jsonschema.Draft202012Validator.check_schema(data)
        resources.append((fn, Resource.from_contents(data, default_specification=DRAFT202012)))
    registry = Registry().with_resources(resources)

    fx = fixtures()
    for key, fn in SCHEMA_FILES.items():
        inst = fx[key]
        schema_arg = fn
        if isinstance(inst, dict) and "__ref__" in inst:
            schema_arg = fn + inst["__ref__"]
            inst = inst["data"]
        with open(os.path.join(EXAMPLE_DIR, f"sample_{key}.json"), "w", encoding="utf-8") as f:
            json.dump(inst, f, indent=2, ensure_ascii=False)
        v = jsonschema.Draft202012Validator({"$ref": schema_arg}, registry=registry)
        errs = list(v.iter_errors(inst))
        if errs:
            for e in errs[:8]:
                print(f"[FAIL] {key}: {list(e.absolute_path)} -> {e.message}")
            return 1
        print(f"[OK] schema valid + sample valid: {fn}")

    godot_bundle_path = os.path.join(EXAMPLE_DIR, "godot_exported_profile.json")
    if os.path.exists(godot_bundle_path):
        with open(godot_bundle_path, "r", encoding="utf-8") as f:
            gb = json.load(f)
        gv = jsonschema.Draft202012Validator({"$ref": "export_bundle.schema.json"}, registry=registry)
        errs = list(gv.iter_errors(gb))
        if errs:
            for e in errs:
                print("[FAIL Godot bundle]", list(e.absolute_path), e.message)
            return 1
        print("[OK] Real Godot SaveStore bundle validated against export_bundle.schema.json")

    poisoned = json.loads(json.dumps(fx["player_projection"]))
    poisoned["preloaded_maps"] = []
    poisoned["entities"][0]["gm_only"] = {"notes": "leak"}
    pv = jsonschema.Draft202012Validator({"$ref": "player_projection.schema.json"}, registry=registry)
    if len(list(pv.iter_errors(poisoned))) == 0:
        print("[FAIL] poisoned PlayerProjection unexpectedly passed!")
        return 1
    print("[OK] negative secrecy check: preloaded_maps + entity gm_only rejected on PlayerProjection")
    return 0


if __name__ == "__main__":
    sys.exit(main())
