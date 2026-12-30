// Exact port of godot/networking/packet_policy.gd (allowlist projection + recursive firewall).

export const FORBIDDEN_PLAYER_KEYS: string[] = [
  'dm_notes', 'gm_notes', 'private_notes', 'secret_notes',
  'hidden_creatures', 'hidden_entities', 'hidden_loot', 'unrevealed_loot',
  'secret_rolls', 'private_rolls', 'gm_private_chronicle', 'secret_chronicle',
  'preloaded_maps', 'unused_maps', 'preloaded_map_ids', 'preloaded_map_slots',
  'procedural_seed', 'generator_seed', 'map_seed', 'private_room_seed',
  'unexplored_tiles', 'all_tiles', 'private_world', 'room_private',
  'undisclosed_properties', 'curse_secret', 'dm_only',
  // protocol v2 additions
  'gm_only', 'gm_name', 'gm_title', 'gm_undo_stack', 'peer_token', 'peer_tokens',
  'peer_token_hash', 'peer_token_hashes', 'stat_block_overrides', 'assigned_loot_ids',
  'secret_hp_override', 'terrain_layers', 'width_squares', 'height_squares',
  'active_map_id', 'map_id', 'campaign_id', 'source_transcript_ids', 'target_value',
];

export type Dict = Record<string, unknown>;

export function findForbiddenKeys(value: unknown, path = '$'): string[] {
  const found: string[] = [];
  if (value !== null && typeof value === 'object' && !Array.isArray(value)) {
    const dict = value as Dict;
    for (const k of Object.keys(dict)) {
      const childPath = `${path}.${k}`;
      if (FORBIDDEN_PLAYER_KEYS.includes(k.toLowerCase())) found.push(childPath);
      found.push(...findForbiddenKeys(dict[k], childPath));
    }
  } else if (Array.isArray(value)) {
    value.forEach((item, i) => found.push(...findForbiddenKeys(item, `${path}[${i}]`)));
  }
  return found;
}

export function projectSeatForPlayer(seat: Dict): Dict {
  return {
    seat_id: String(seat.seat_id ?? ''),
    display_name: String(seat.display_name ?? ''),
    is_gm: Boolean(seat.is_gm),
    ready: Boolean(seat.ready),
    connected: seat.connected === undefined ? true : Boolean(seat.connected),
    character_label: String(seat.character_label ?? ''),
  };
}

export function projectLobbyForPlayer(privateLobby: Dict): Dict {
  const publicSeats: Dict[] = [];
  const rawSeats = privateLobby.seats;
  if (Array.isArray(rawSeats)) {
    for (const s of rawSeats) {
      if (s && typeof s === 'object' && !Array.isArray(s)) publicSeats.push(projectSeatForPlayer(s as Dict));
    }
  }
  return {
    room_name: String(privateLobby.room_name ?? 'TableChronicle Room'),
    room_code: String(privateLobby.room_code ?? ''),
    gm_display_name: String(privateLobby.gm_display_name ?? 'Game Master'),
    revision: Number(privateLobby.revision ?? 1),
    paused: Boolean(privateLobby.paused),
    seats: publicSeats,
  };
}

export function computeHpBand(current: number, maxHp: number): string {
  if (current <= 0) return 'down';
  if (maxHp <= 0) return 'healthy';
  if (current * 4 <= maxHp) return 'critical';
  if (current * 2 <= maxHp) return 'bloodied';
  return 'healthy';
}

export function projectEntityForPlayer(e: Dict): Dict | null {
  if (String(e.visibility ?? 'visible') === 'hidden') return null;
  const out: Dict = {
    entity_id: String(e.entity_id ?? ''),
    kind: String(e.kind ?? 'prop'),
    name: String(e.public_name ?? ''),
    size_squares: Number(e.size_squares ?? 1),
    pos: { x: Number((e.pos as Dict)?.x ?? 0), y: Number((e.pos as Dict)?.y ?? 0) },
    conditions: Array.isArray(e.conditions) ? [...(e.conditions as unknown[])] : [],
    hp_band: null,
  };
  if (['player', 'npc', 'creature'].includes(String(e.kind))) {
    const hp = (e.hp ?? {}) as Dict;
    out.hp_band = computeHpBand(Number(hp.current ?? 0), Number(hp.max ?? 1));
  }
  if (e.kind === 'loot_pile' && Array.isArray(e.inventory)) {
    out.public_loot_labels = (e.inventory as Dict[]).map((i) => String(i.public_label ?? 'Something'));
  }
  return out;
}

// Canonical projection entry point (mirrors PacketPolicy.project_for_player in GDScript)
export function projectForPlayer(campaign: Dict, seatId: string): Dict {
  const meta = (campaign.session_meta ?? {}) as Dict;
  const rules = (campaign.rules ?? {}) as Dict;
  const audio = (meta.audio_state ?? {}) as Dict;
  const seats = Array.isArray(campaign.seats) ? (campaign.seats as Dict[]).map((s) => ({
    seat_id: String(s.seat_id ?? ''), player_name: String(s.player_name ?? ''),
    character_id: s.character_id ?? null, figurine_entity_id: s.figurine_entity_id ?? null,
    connected: Boolean(s.connected ?? true), ready: Boolean(s.ready),
  })) : [];
  const entities = Array.isArray(campaign.entities)
    ? (campaign.entities as Dict[]).map(projectEntityForPlayer).filter((x): x is Dict => x !== null)
    : [];
  const chroniclePublic = Array.isArray(campaign.chronicle_entries)
    ? (campaign.chronicle_entries as Dict[]).filter((c) => String(c.audience) === 'all')
        .map((c) => ({ id: String(c.id), timestamp: String(c.timestamp), channel: String(c.channel), audience: 'all', payload: JSON.parse(JSON.stringify(c.payload ?? {})) }))
    : [];
  return {
    session: {
      title: String(meta.title ?? 'TableChronicle Session'),
      status: String(meta.status ?? 'active'),
      active_map_token: null,
      round_number: Number(meta.round_number ?? 0),
      turn_index: Number(meta.turn_index ?? 0),
      combat_mode: Boolean(meta.combat_mode),
      paused: Boolean(rules.paused),
      audio: { ambience_id: audio.ambience_id ?? null, master_volume: Number(audio.master_volume ?? 0.8) },
    },
    seats, entities, chronicle_public: chroniclePublic,
    my_seat_id: seatId, my_character: null,
  };
}

export function generateShortCode(): string {
  const letters = 'BCDFGHJKLMNPQRSTVWXYZ';
  let out = '';
  for (let i = 0; i < 4; i++) out += letters.charAt(Math.floor(Math.random() * letters.length));
  return out + '-' + String(Math.floor(Math.random() * 100)).padStart(2, '0');
}
