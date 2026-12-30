class_name ScenarioRegistry
extends RefCounted
## Registry of pre-prepared D&D 5e (2024) scenario themes for TableChronicle.
## Maps scenario IDs to level ranges, hooks, ambience IDs, generator configs,
## customizable NPC seeds, encounter lists, and loot tables.
##
## GM-ONLY DATA. Hooks/encounters/NPC attitudes/loot tables must never reach a
## player payload - use public_brief() for anything player-facing, and let
## LanProjection strip the rest.
##
## Coverage: 14 themes covering all 12 `map_state.schema.json` scenario_template_id
## values. `sewers` and `mountain_pass` are bonus themes that reuse the `dungeon`
## and `cave` map templates respectively (see map_state_template).
##
## Fixes over the first draft (covered by tests/test_scenario_registry.gd):
##   - Schema alignment: "castle" -> "castle_keep", "arcane_sanctum" -> "wizard_tower"
##     (old ids kept as aliases). Added `crypt` and `ship_deck` so every schema
##     template is reachable; without them to_map_state() silently fell back to
##     "dungeon" and four themes could not produce a schema-valid MapState.
##   - Audio reality check: only 5 ambience loops exist in ASSET_LIST.md
##     (amb_dungeon_deep / amb_tavern_warm / amb_forest_night / amb_combat_tense /
##     amb_dragon_lair). The draft referenced 8 loops that do not exist, which would
##     silently fail to load. ambience_id now always names a REAL slot; the aspirational
##     name is preserved in `ambience_planned` for when those assets are produced.
##   - sfx_rubble_shift is not one of the 22 ASSET_LIST SFX -> sfx_thunder_crack.
##   - level_range is now {min,max} ints (schema requires an object, not "1-4").
##   - Per-theme `lighting` preset (schema requires ambient_darkness/tint/firelight_glow).
##   - Loot id unified with the generator's canonical "loot_potion_healing".
##   - Deterministic seeds: derive_seed()/build_preload_set() so preloaded maps are
##     reproducible instead of falling back to Time.get_ticks_usec().
##   - apply_loot_tables() actually wires scenario loot into chest gm_only blocks,
##     and npc_entity_seeds() emits MapCanvas-ready placement templates.

const Gen := preload("res://scripts/map/dungeon_map_generator.gd")

## schemas/map_state.schema.json scenario_template_id enum (12 values).
const SCHEMA_TEMPLATES := [
	"dungeon", "forest", "tavern", "city", "cave", "castle_keep",
	"ruins", "dragon_lair", "crypt", "swamp", "wizard_tower", "ship_deck"
]

## The ONLY ambience loops defined in ASSET_LIST.md / assets/asset_manifest.json.
const AMBIENCE_IDS := [
	"amb_dungeon_deep", "amb_tavern_warm", "amb_forest_night",
	"amb_combat_tense", "amb_dragon_lair"
]

## The 22 SFX cues defined in ASSET_LIST.md (res://assets/audio/sfx/<id>.ogg).
const SFX_IDS := [
	"sfx_sword_clash", "sfx_blade_hit", "sfx_bow_draw", "sfx_arrow_fly", "sfx_fireball_blast",
	"sfx_heal_chime", "sfx_shield_block", "sfx_door_creak", "sfx_door_knock", "sfx_footsteps_stone",
	"sfx_coins_pouch", "sfx_page_turn", "sfx_thunder_crack", "sfx_dragon_roar", "sfx_wolf_howl",
	"sfx_goblin_growl", "sfx_wingbeats_heavy", "sfx_heartbeat_fast", "sfx_bell_toll",
	"sfx_dice_roll_wood", "sfx_level_up_fanfare", "sfx_arcane_shimmer"
]

## Backward-compatible ids from the first draft.
const ALIASES := {
	"castle": "castle_keep",
	"arcane_sanctum": "wizard_tower"
}

const FALLBACK_ID := "dungeon"
const NPC_FIGURINE := "res://assets/images/tokens/mini_fighter_painted.png"

const SCENARIOS := {
	"forest": {
		"id": "forest",
		"title": "Whispering Timberland",
		"level_range": {
			"min": 1,
			"max": 4
		},
		"map_state_template": "forest",
		"ambience_id": "amb_forest_night",
		"ambience_planned": "amb_forest_night",
		"combat_ambience_id": "amb_combat_tense",
		"default_sfx": ["sfx_wolf_howl", "sfx_bow_draw", "sfx_footsteps_stone"],
		"description": "Ancient pine canopies, moss-choked trails, and hollow shrines where poachers and fey scouts cross paths.",
		"hooks": ["A supply wagon vanished off the king's road before dusk.", "Lantern lights blink from inside a hollow oak twice per hour."],
		"generator": {
			"width_squares": 35,
			"height_squares": 35,
			"loop_chance": 0.22,
			"moss_chance": 0.55,
			"water_chance": 0.14,
			"dead_end_prune_ratio": 0.25
		},
		"encounters": ["Wolf Pack", "Goblin Ambushers", "Blighted Treant Sapling"],
		"npcs": [
			{
				"id": "npc_ranger_scout",
				"name": "Mirelle Reed",
				"species": "Elf",
				"role": "Scout",
				"attitude": "cautious"
			}
		],
		"loot_table": ["loot_potion_healing", "loot_silver_brooch", "loot_hunter_cloak"],
		"lighting": {
			"ambient_darkness": 0.55,
			"ambient_tint_hex": "#1d2a1c",
			"firelight_glow": true
		}
	},
	"dungeon": {
		"id": "dungeon",
		"title": "Sunken Vaults",
		"level_range": {
			"min": 1,
			"max": 6
		},
		"map_state_template": "dungeon",
		"ambience_id": "amb_dungeon_deep",
		"ambience_planned": "amb_dungeon_deep",
		"combat_ambience_id": "amb_combat_tense",
		"default_sfx": ["sfx_door_creak", "sfx_blade_hit", "sfx_coins_pouch"],
		"description": "Flooded flagstones, iron-banded doors, and dead-end alcoves hiding old reliquaries.",
		"hooks": ["The vault's tide gate opened from the inside during a storm.", "A rival delve team left chalk arrows pointing toward the choir room."],
		"generator": {
			"width_squares": 39,
			"height_squares": 39,
			"loop_chance": 0.14,
			"moss_chance": 0.22,
			"water_chance": 0.12,
			"dead_end_prune_ratio": 0.35
		},
		"encounters": ["Skeleton Warriors", "Goblin Raiders", "Gelatinous Cube"],
		"npcs": [
			{
				"id": "npc_delver",
				"name": "Corin Ash",
				"species": "Dwarf",
				"role": "Trapped Delver",
				"attitude": "grateful"
			}
		],
		"loot_table": ["loot_chest_coins", "loot_scroll_shield", "loot_iron_key"],
		"lighting": {
			"ambient_darkness": 0.85,
			"ambient_tint_hex": "#1b2030",
			"firelight_glow": true
		}
	},
	"tavern": {
		"id": "tavern",
		"title": "The Oxblood Flagon",
		"level_range": {
			"min": 1,
			"max": 5
		},
		"map_state_template": "tavern",
		"ambience_id": "amb_tavern_warm",
		"ambience_planned": "amb_tavern_warm",
		"combat_ambience_id": "amb_combat_tense",
		"default_sfx": ["sfx_coins_pouch", "sfx_door_knock", "sfx_sword_clash"],
		"description": "Hearth-lit timber rooms, cellar passages, and back-stair smugglers' caches.",
		"hooks": ["A courier slips a wax-sealed ledger into the party's stew pot.", "Cellar kegs are thumping in time with footsteps beneath the floorboards."],
		"generator": {
			"width_squares": 25,
			"height_squares": 25,
			"loop_chance": 0.26,
			"moss_chance": 0.04,
			"water_chance": 0.02,
			"dead_end_prune_ratio": 0.5
		},
		"encounters": ["Rowdy Ruffians", "Cellar Rat Swarm", "Doppelganger Patron"],
		"npcs": [
			{
				"id": "npc_innkeeper",
				"name": "Bramwel Tallow",
				"species": "Human",
				"role": "Innkeeper",
				"attitude": "friendly"
			}
		],
		"loot_table": ["loot_spiced_wine", "loot_guild_token", "loot_dagger_silvered"],
		"lighting": {
			"ambient_darkness": 0.3,
			"ambient_tint_hex": "#3a2a18",
			"firelight_glow": true
		}
	},
	"city": {
		"id": "city",
		"title": "Lantern Ward",
		"level_range": {
			"min": 2,
			"max": 8
		},
		"map_state_template": "city",
		"ambience_id": "amb_tavern_warm",
		"ambience_planned": "amb_city_market",
		"combat_ambience_id": "amb_combat_tense",
		"default_sfx": ["sfx_footsteps_stone", "sfx_bell_toll", "sfx_page_turn"],
		"description": "Cobblestone alleys, bridged tenements, watch checkpoints, and rooftop escape lines.",
		"hooks": ["The magistrate's signet ring turned up in a pawnshop ledger.", "Curfew bells ring early while carriages bolt toward the river gate."],
		"generator": {
			"width_squares": 41,
			"height_squares": 41,
			"loop_chance": 0.3,
			"moss_chance": 0.08,
			"water_chance": 0.06,
			"dead_end_prune_ratio": 0.3
		},
		"encounters": ["City Watch Patrol", "Thieves' Guild Cutthroats", "Clockwork Enforcer"],
		"npcs": [
			{
				"id": "npc_archivist",
				"name": "Sera Vance",
				"species": "Tiefling",
				"role": "Broker",
				"attitude": "transactional"
			}
		],
		"loot_table": ["loot_writ_of_passage", "loot_boots_quiet", "loot_gold_purse"],
		"lighting": {
			"ambient_darkness": 0.45,
			"ambient_tint_hex": "#24202c",
			"firelight_glow": true
		}
	},
	"cave": {
		"id": "cave",
		"title": "Echoing Grotto",
		"level_range": {
			"min": 1,
			"max": 7
		},
		"map_state_template": "cave",
		"ambience_id": "amb_dungeon_deep",
		"ambience_planned": "amb_cave_drips",
		"combat_ambience_id": "amb_combat_tense",
		"default_sfx": ["sfx_wingbeats_heavy", "sfx_goblin_growl", "sfx_heartbeat_fast"],
		"description": "Limestone chimneys, subterranean pools, slick ledges, and ambush tunnels.",
		"hooks": ["Blue mineral spores began glowing along the miners' rail line.", "A horn echoes from below every time a torch is extinguished."],
		"generator": {
			"width_squares": 37,
			"height_squares": 37,
			"loop_chance": 0.18,
			"moss_chance": 0.3,
			"water_chance": 0.2,
			"dead_end_prune_ratio": 0.2
		},
		"encounters": ["Stirge Flock", "Cave Fisher", "Umber Hulk"],
		"npcs": [
			{
				"id": "npc_prospect",
				"name": "Toma Flint",
				"species": "Gnome",
				"role": "Surveyor",
				"attitude": "wary"
			}
		],
		"loot_table": ["loot_raw_quartz", "loot_pickaxe_masterwork", "loot_antitoxin"],
		"lighting": {
			"ambient_darkness": 0.9,
			"ambient_tint_hex": "#141a20",
			"firelight_glow": true
		}
	},
	"castle_keep": {
		"id": "castle_keep",
		"title": "Ironspire Keep",
		"level_range": {
			"min": 5,
			"max": 12
		},
		"map_state_template": "castle_keep",
		"ambience_id": "amb_dungeon_deep",
		"ambience_planned": "amb_castle_halls",
		"combat_ambience_id": "amb_combat_tense",
		"default_sfx": ["sfx_door_creak", "sfx_shield_block", "sfx_bell_toll"],
		"description": "Curtain walls, murder holes, banquet galleries, and spiral guard towers.",
		"hooks": ["The garrison banners are lowered, yet braziers still burn on the ramparts.", "A traitor left the postern gate unbarred for a midnight relief."],
		"generator": {
			"width_squares": 43,
			"height_squares": 43,
			"loop_chance": 0.2,
			"moss_chance": 0.12,
			"water_chance": 0.08,
			"dead_end_prune_ratio": 0.35
		},
		"encounters": ["Knight Defenders", "Crossbow Sentries", "Hellhound"],
		"npcs": [
			{
				"id": "npc_castellan",
				"name": "Lady Halcyon",
				"species": "Human",
				"role": "Castellan",
				"attitude": "stoic"
			}
		],
		"loot_table": ["loot_plate_trim", "loot_banner_seal", "loot_potion_greater_healing"],
		"lighting": {
			"ambient_darkness": 0.6,
			"ambient_tint_hex": "#232634",
			"firelight_glow": true
		}
	},
	"ruins": {
		"id": "ruins",
		"title": "Shattered Cloister",
		"level_range": {
			"min": 3,
			"max": 9
		},
		"map_state_template": "ruins",
		"ambience_id": "amb_forest_night",
		"ambience_planned": "amb_ruins_wind",
		"combat_ambience_id": "amb_combat_tense",
		"default_sfx": ["sfx_arcane_shimmer", "sfx_page_turn", "sfx_thunder_crack"],
		"description": "Collapsed colonnades, broken sundials, overgrown courtyards, and warded crypts.",
		"hooks": ["Sunbeams hit the altar at noon and wake stone guardians.", "Treasure hunters dug beneath the west statue and broke a seal."],
		"generator": {
			"width_squares": 37,
			"height_squares": 37,
			"loop_chance": 0.24,
			"moss_chance": 0.45,
			"water_chance": 0.1,
			"dead_end_prune_ratio": 0.3
		},
		"encounters": ["Animated Armor", "Gargoyles", "Wight Priest"],
		"npcs": [
			{
				"id": "npc_scholar",
				"name": "Master Oakhaven",
				"species": "Dragonborn",
				"role": "Reliquary Scholar",
				"attitude": "curious"
			}
		],
		"loot_table": ["loot_sun_tablet", "loot_ring_protection", "loot_spell_scroll"],
		"lighting": {
			"ambient_darkness": 0.5,
			"ambient_tint_hex": "#2a2a22",
			"firelight_glow": true
		}
	},
	"dragon_lair": {
		"id": "dragon_lair",
		"title": "Caldera of Cinders",
		"level_range": {
			"min": 10,
			"max": 18
		},
		"map_state_template": "dragon_lair",
		"ambience_id": "amb_dragon_lair",
		"ambience_planned": "amb_dragon_lair",
		"combat_ambience_id": "amb_combat_tense",
		"default_sfx": ["sfx_dragon_roar", "sfx_fireball_blast", "sfx_heartbeat_fast"],
		"description": "Obsidian terraces, magma fissures, gold-choked vaults, and vertical stalactite cover.",
		"hooks": ["Ash falls like snow three leagues downwind from the ridge.", "A stolen dragon egg's warmth is fading before its hatch-day."],
		"generator": {
			"width_squares": 45,
			"height_squares": 45,
			"loop_chance": 0.16,
			"moss_chance": 0.0,
			"water_chance": 0.0,
			"dead_end_prune_ratio": 0.25
		},
		"encounters": ["Kobold Dragonshields", "Magmin", "Adult Red Dragon"],
		"npcs": [
			{
				"id": "npc_prisoner",
				"name": "Vespera",
				"species": "Half-Elf",
				"role": "Captured Cartographer",
				"attitude": "desperate"
			}
		],
		"loot_table": ["loot_hoard_platinum", "loot_dragonscale_shield", "loot_flame_tongue"],
		"lighting": {
			"ambient_darkness": 0.7,
			"ambient_tint_hex": "#3a1a12",
			"firelight_glow": true
		}
	},
	"swamp": {
		"id": "swamp",
		"title": "Blackwater Fen",
		"level_range": {
			"min": 2,
			"max": 7
		},
		"map_state_template": "swamp",
		"ambience_id": "amb_forest_night",
		"ambience_planned": "amb_swamp_mist",
		"combat_ambience_id": "amb_combat_tense",
		"default_sfx": ["sfx_wolf_howl", "sfx_arcane_shimmer", "sfx_heartbeat_fast"],
		"description": "Corduroy causeways, sunken barges, peat islands, and hag-marked cypress groves.",
		"hooks": ["Will-o'-wisps lure river barges onto submerged pilings.", "A village elder asks for a lock of hair in exchange for safe passage."],
		"generator": {
			"width_squares": 35,
			"height_squares": 35,
			"loop_chance": 0.2,
			"moss_chance": 0.5,
			"water_chance": 0.32,
			"dead_end_prune_ratio": 0.2
		},
		"encounters": ["Lizardfolk Raiders", "Shambling Mound", "Green Hag"],
		"npcs": [
			{
				"id": "npc_ferryman",
				"name": "Old Pike",
				"species": "Human",
				"role": "Ferryman",
				"attitude": "pragmatic"
			}
		],
		"loot_table": ["loot_bog_amber", "loot_potion_water_breathing", "loot_totem_charm"],
		"lighting": {
			"ambient_darkness": 0.6,
			"ambient_tint_hex": "#1c2620",
			"firelight_glow": true
		}
	},
	"sewers": {
		"id": "sewers",
		"title": "The Cistern Underbelly",
		"level_range": {
			"min": 1,
			"max": 6
		},
		"map_state_template": "dungeon",
		"ambience_id": "amb_dungeon_deep",
		"ambience_planned": "amb_sewers_echo",
		"combat_ambience_id": "amb_combat_tense",
		"default_sfx": ["sfx_footsteps_stone", "sfx_door_creak", "sfx_goblin_growl"],
		"description": "Brick aqueducts, sluice gates, maintenance alcoves, and smugglers' grates.",
		"hooks": ["Contraband crates float past the grating stamped with noble crests.", "A sluice lock jams mid-cycle, threatening to flood the lower ward."],
		"generator": {
			"width_squares": 37,
			"height_squares": 37,
			"loop_chance": 0.28,
			"moss_chance": 0.25,
			"water_chance": 0.26,
			"dead_end_prune_ratio": 0.3
		},
		"encounters": ["Wererat", "Otyugh", "Sewer Swarm"],
		"npcs": [
			{
				"id": "npc_ratcatcher",
				"name": "Pip Gutter",
				"species": "Halfling",
				"role": "Guide",
				"attitude": "skittish"
			}
		],
		"loot_table": ["loot_master_thieves_tools", "loot_smuggler_manifest", "loot_silver_coins"],
		"lighting": {
			"ambient_darkness": 0.88,
			"ambient_tint_hex": "#1a2018",
			"firelight_glow": true
		}
	},
	"mountain_pass": {
		"id": "mountain_pass",
		"title": "Frostfang Switchbacks",
		"level_range": {
			"min": 4,
			"max": 10
		},
		"map_state_template": "cave",
		"ambience_id": "amb_forest_night",
		"ambience_planned": "amb_mountain_gale",
		"combat_ambience_id": "amb_combat_tense",
		"default_sfx": ["sfx_wingbeats_heavy", "sfx_bow_draw", "sfx_shield_block"],
		"description": "Narrow ledges, watch-shrines, avalanche rubble, and toll-bridge chokepoints.",
		"hooks": ["Signal braziers on the ridge went dark one by one at sundown.", "An exiled clan demands a tribute before lowering the rope bridge."],
		"generator": {
			"width_squares": 39,
			"height_squares": 33,
			"loop_chance": 0.12,
			"moss_chance": 0.05,
			"water_chance": 0.04,
			"dead_end_prune_ratio": 0.35
		},
		"encounters": ["Frost Giants' Hounds", "Orc Raiders", "Wyvern"],
		"npcs": [
			{
				"id": "npc_beacon_keeper",
				"name": "Hilda Crag",
				"species": "Goliath",
				"role": "Beacon Keeper",
				"attitude": "loyal"
			}
		],
		"loot_table": ["loot_winter_cloak", "loot_horn_of_valhalla_brass", "loot_gems_sapphire"],
		"lighting": {
			"ambient_darkness": 0.4,
			"ambient_tint_hex": "#202836",
			"firelight_glow": true
		}
	},
	"wizard_tower": {
		"id": "wizard_tower",
		"title": "Orrery of Glass",
		"level_range": {
			"min": 7,
			"max": 15
		},
		"map_state_template": "wizard_tower",
		"ambience_id": "amb_dungeon_deep",
		"ambience_planned": "amb_sanctum_hum",
		"combat_ambience_id": "amb_combat_tense",
		"default_sfx": ["sfx_arcane_shimmer", "sfx_page_turn", "sfx_level_up_fanfare"],
		"description": "Glyph-lined chambers, rotating bridges, scriptoriums, and containment wards.",
		"hooks": ["The archmage's clockwork servants locked the doors to finish a ritual.", "A torn spellbook page hovers above the center dais, rewriting nearby runes."],
		"generator": {
			"width_squares": 35,
			"height_squares": 35,
			"loop_chance": 0.25,
			"moss_chance": 0.0,
			"water_chance": 0.08,
			"dead_end_prune_ratio": 0.4
		},
		"encounters": ["Spectators", "Shield Guardian", "Mage Renegade"],
		"npcs": [
			{
				"id": "npc_apprentice",
				"name": "Alder Quill",
				"species": "High Elf",
				"role": "Apprentice",
				"attitude": "panicked"
			}
		],
		"loot_table": ["loot_pearl_of_power", "loot_wand_of_magic_missiles", "loot_arcane_codex"],
		"lighting": {
			"ambient_darkness": 0.65,
			"ambient_tint_hex": "#1e1a30",
			"firelight_glow": true
		}
	},
	"crypt": {
		"id": "crypt",
		"title": "The Pale Reliquary",
		"level_range": {
			"min": 3,
			"max": 10
		},
		"map_state_template": "crypt",
		"ambience_id": "amb_dungeon_deep",
		"ambience_planned": "amb_dungeon_deep",
		"combat_ambience_id": "amb_combat_tense",
		"default_sfx": ["sfx_door_creak", "sfx_arcane_shimmer", "sfx_heartbeat_fast"],
		"description": "Ranked sarcophagi, ossuary niches, sealed family vaults, and a consecrated crossing.",
		"hooks": ["Every grave lamp in the district guttered out on the same night.", "The sexton's ledger lists a burial that no one remembers attending."],
		"generator": {
			"width_squares": 37,
			"height_squares": 37,
			"loop_chance": 0.16,
			"moss_chance": 0.28,
			"water_chance": 0.06,
			"dead_end_prune_ratio": 0.3
		},
		"encounters": ["Ghoul Pack", "Wraith", "Crypt Warden"],
		"npcs": [
			{
				"id": "npc_sextion",
				"name": "Brother Elowen",
				"species": "Human",
				"role": "Grave Keeper",
				"attitude": "grim"
			}
		],
		"loot_table": ["loot_burial_signet", "loot_scroll_gentle_repose", "loot_silver_censer"],
		"lighting": {
			"ambient_darkness": 0.92,
			"ambient_tint_hex": "#16181f",
			"firelight_glow": true
		}
	},
	"ship_deck": {
		"id": "ship_deck",
		"title": "The Saltmarrow Prize",
		"level_range": {
			"min": 2,
			"max": 9
		},
		"map_state_template": "ship_deck",
		"ambience_id": "amb_forest_night",
		"ambience_planned": "amb_forest_night",
		"combat_ambience_id": "amb_combat_tense",
		"default_sfx": ["sfx_footsteps_stone", "sfx_bell_toll", "sfx_sword_clash"],
		"description": "Pitched planking, cargo holds, rope-lashed gunwales, and a listing captain's cabin.",
		"hooks": ["A derelict drifts into harbour with its lanterns lit and no crew aboard.", "The tide chart in the harbormaster's office has been rewritten in salt."],
		"generator": {
			"width_squares": 39,
			"height_squares": 25,
			"loop_chance": 0.22,
			"moss_chance": 0.1,
			"water_chance": 0.3,
			"dead_end_prune_ratio": 0.35
		},
		"encounters": ["Sahuagin Boarders", "Swashbuckler Crew", "Reef Shark"],
		"npcs": [
			{
				"id": "npc_bosun",
				"name": "Kessa Ropewell",
				"species": "Half-Orc",
				"role": "Bosun",
				"attitude": "gruff"
			}
		],
		"loot_table": ["loot_navigators_compass", "loot_cargo_manifest", "loot_potion_water_breathing"],
		"lighting": {
			"ambient_darkness": 0.35,
			"ambient_tint_hex": "#1a2430",
			"firelight_glow": true
		}
	}
}


## Sorted list of every registered scenario id (aliases excluded).
static func list_ids() -> Array[String]:
	var keys: Array[String] = []
	for k in SCENARIOS.keys():
		keys.append(str(k))
	keys.sort()
	return keys


## Normalize + resolve aliases. Returns "" for unknown ids (no silent fallback).
static func resolve_id(scenario_id: String) -> String:
	var key := scenario_id.strip_edges().to_lower()
	if ALIASES.has(key):
		key = str(ALIASES[key])
	return key if SCENARIOS.has(key) else ""


static func has_scenario(scenario_id: String) -> bool:
	return resolve_id(scenario_id) != ""


## Deep copy of a scenario. Unknown ids fall back to "dungeon" (see get_scenario_strict
## for a non-fallback variant, and resolve_id to detect typos).
static func get_scenario(scenario_id: String) -> Dictionary:
	var key := resolve_id(scenario_id)
	if key == "":
		key = FALLBACK_ID
	return (SCENARIOS[key] as Dictionary).duplicate(true)


## Strict lookup: {} when the id is unknown, so callers can surface a real error.
static func get_scenario_strict(scenario_id: String) -> Dictionary:
	var key := resolve_id(scenario_id)
	if key == "":
		return {}
	return (SCENARIOS[key] as Dictionary).duplicate(true)


## The schema-valid map template this theme renders as (map_state.schema.json enum).
static func schema_template_for(scenario_id: String) -> String:
	var s := get_scenario(scenario_id)
	return str(s.get("map_state_template", FALLBACK_ID))


## Compact rows for a GM scenario picker (GM-only: includes level range + ambience).
static func list_for_gm() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for id in list_ids():
		var s: Dictionary = SCENARIOS[id]
		out.append({
			"id": id,
			"title": str(s.get("title", id)),
			"level_range": (s.get("level_range", {}) as Dictionary).duplicate(true),
			"ambience_id": str(s.get("ambience_id", "amb_dungeon_deep")),
			"map_state_template": str(s.get("map_state_template", FALLBACK_ID))
		})
	return out


## ONLY player-safe fields. Never expose hooks[1], encounters, npcs or loot_table.
static func public_brief(scenario_id: String) -> Dictionary:
	var s := get_scenario(scenario_id)
	var hooks: Array = s.get("hooks", [])
	return {
		"id": str(s.get("id", FALLBACK_ID)),
		"title": str(s.get("title", "")),
		"description": str(s.get("description", "")),
		"hook_public": str(hooks[0]) if not hooks.is_empty() else "",
		"level_range": (s.get("level_range", {}) as Dictionary).duplicate(true)
	}


## Config for DungeonMapGenerator.generate(). Carries ONLY generator knobs + public
## labels + the schema template; no hooks/encounters/loot/NPCs leak into the map dict.
## seed_val == 0 means "let the generator pick a time-based seed" (NOT reproducible);
## pass derive_seed() for preloaded maps you intend to regenerate.
static func build_generator_config(scenario_id: String, seed_val: int = 0) -> Dictionary:
	var s := get_scenario(scenario_id)
	var cfg: Dictionary = (s.get("generator", {}) as Dictionary).duplicate(true)
	cfg["scenario_id"] = str(s.get("id", FALLBACK_ID))
	cfg["scenario_template_id"] = str(s.get("map_state_template", FALLBACK_ID))
	cfg["map_name"] = str(s.get("title", "Dungeon"))
	cfg["ambience_id"] = str(s.get("ambience_id", "amb_dungeon_deep"))
	var lr: Dictionary = s.get("level_range", {"min": 1, "max": 3})
	cfg["level_min"] = int(lr.get("min", 1))
	cfg["level_max"] = int(lr.get("max", 3))
	var light: Dictionary = s.get("lighting", {})
	cfg["ambient_darkness"] = float(light.get("ambient_darkness", 0.85))
	cfg["ambient_tint_hex"] = str(light.get("ambient_tint_hex", "#1b2030"))
	cfg["firelight_glow"] = bool(light.get("firelight_glow", true))
	if seed_val != 0:
		cfg["seed"] = absi(seed_val)
	return cfg


## Stable, reproducible seed for (theme, session, slot). Same inputs -> same map on
## every device, which is what CampaignState.preloaded_maps regeneration needs.
static func derive_seed(scenario_id: String, session_seed: int, index: int = 0) -> int:
	var key := resolve_id(scenario_id)
	if key == "":
		key = FALLBACK_ID
	var h := absi(key.hash()) % 1000000007
	var base := absi(session_seed) % 1000000007
	var mixed := base * 1000003 + h * 31 + absi(index) * 7919
	return absi(mixed) % 2147483647


## Deterministic preload set: one generator config per theme, stable seeds.
static func build_preload_set(scenario_ids: Array, session_seed: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for i in range(scenario_ids.size()):
		var id := str(scenario_ids[i])
		out.append(build_generator_config(id, derive_seed(id, session_seed, i)))
	return out


## Generate the runtime map AND its schema-valid MapState v1.0.0 persistence form.
## Returns {"runtime": <map dict>, "map_state": <MapState>, "config": <cfg>}.
## Store map_state in CampaignState.preloaded_maps and runtime["entities"] in
## CampaignState.entities (MapState forbids entities). GM-side only.
static func build_map(scenario_id: String, seed_val: int = 0) -> Dictionary:
	var cfg := build_generator_config(scenario_id, seed_val)
	var runtime := Gen.generate(cfg)
	apply_loot_tables(runtime, scenario_id)
	var map_state := Gen.to_map_state(runtime, cfg)
	return {"runtime": runtime, "map_state": map_state, "config": cfg}


## Replace the generator's placeholder chest loot with this theme's loot table.
## Returns the number of chests updated. GM-only block; LanProjection strips it.
static func apply_loot_tables(map_data: Dictionary, scenario_id: String) -> int:
	var s := get_scenario(scenario_id)
	var table: Array = s.get("loot_table", [])
	var updated := 0
	for ent in map_data.get("entities", []):
		if not (ent is Dictionary):
			continue
		if str(ent.get("kind", "")) != "loot":
			continue
		var gm: Dictionary = ent.get("gm_only", {})
		gm["assigned_loot_ids"] = table.duplicate(true)
		ent["gm_only"] = gm
		updated += 1
	return updated


## MapCanvas-ready placement templates for this theme's NPCs. No position is set:
## the GM drops them with MapCanvas.arm_entity_placement(). Hidden until revealed.
static func npc_entity_seeds(scenario_id: String) -> Array[Dictionary]:
	var s := get_scenario(scenario_id)
	var sid := str(s.get("id", FALLBACK_ID))
	var out: Array[Dictionary] = []
	for npc in s.get("npcs", []):
		if not (npc is Dictionary):
			continue
		out.append({
			"id": "%s_%s" % [sid, str(npc.get("id", "npc"))],
			"kind": "npc",
			"name": str(npc.get("name", "Stranger")),
			"size_squares": 1,
			"visibility": "hidden",
			"conditions": [],
			"figurine": {"asset": NPC_FIGURINE, "rim_color": "#6FA8DC"},
			"inventory_public": [],
			"gm_only": {
				"notes": "%s (%s) - %s, %s" % [str(npc.get("role", "")), str(npc.get("species", "")),
					str(npc.get("attitude", "")), sid],
				"assigned_loot_ids": []
			}
		})
	return out


## Self-check against ASSET_LIST + map_state.schema.json. Empty array == healthy.
## Called by tests/test_scenario_registry.gd; safe to run in a debug build too.
static func validate() -> Array[String]:
	var problems: Array[String] = []
	for id in list_ids():
		var s: Dictionary = SCENARIOS[id]
		if str(s.get("id", "")) != id:
			problems.append("%s: id field mismatch" % id)
		if not (str(s.get("map_state_template", "")) in SCHEMA_TEMPLATES):
			problems.append("%s: map_state_template not in schema enum" % id)
		if not (str(s.get("ambience_id", "")) in AMBIENCE_IDS):
			problems.append("%s: ambience_id not in ASSET_LIST" % id)
		if not (str(s.get("combat_ambience_id", "")) in AMBIENCE_IDS):
			problems.append("%s: combat_ambience_id not in ASSET_LIST" % id)
		for cue in s.get("default_sfx", []):
			if not (str(cue) in SFX_IDS):
				problems.append("%s: sfx %s not in ASSET_LIST" % [id, str(cue)])
		var lr: Dictionary = s.get("level_range", {})
		var lo := int(lr.get("min", 0))
		var hi := int(lr.get("max", 0))
		if lo < 1 or hi > 20 or lo > hi:
			problems.append("%s: level_range out of 1..20 or inverted" % id)
		var g: Dictionary = s.get("generator", {})
		var w := int(g.get("width_squares", 0))
		var h := int(g.get("height_squares", 0))
		if w < 19 or h < 19 or w % 2 == 0 or h % 2 == 0:
			problems.append("%s: generator dims must be odd and >= 19" % id)
		if float(g.get("loop_chance", 0.0)) > 0.5:
			problems.append("%s: loop_chance above generator clamp 0.5" % id)
		if float(g.get("moss_chance", 0.0)) > 0.8:
			problems.append("%s: moss_chance above generator clamp 0.8" % id)
		if float(g.get("water_chance", 0.0)) > 0.4:
			problems.append("%s: water_chance above generator clamp 0.4" % id)
		if float(g.get("dead_end_prune_ratio", 0.0)) > 0.9:
			problems.append("%s: dead_end_prune_ratio above generator clamp 0.9" % id)
		var light: Dictionary = s.get("lighting", {})
		if not (light.has("ambient_darkness") and light.has("ambient_tint_hex") and light.has("firelight_glow")):
			problems.append("%s: lighting missing schema-required keys" % id)
		if (s.get("hooks", []) as Array).size() < 1:
			problems.append("%s: needs at least one public hook" % id)
	for alias in ALIASES.keys():
		if not SCENARIOS.has(str(ALIASES[alias])):
			problems.append("alias %s points at a missing scenario" % str(alias))
	for tmpl in SCHEMA_TEMPLATES:
		var found := false
		for id in list_ids():
			if str((SCENARIOS[id] as Dictionary).get("map_state_template", "")) == tmpl:
				found = true
				break
		if not found:
			problems.append("schema template %s has no scenario" % tmpl)
	return problems
