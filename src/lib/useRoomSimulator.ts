import { useState } from 'react';
import { encode, decode, formatInput, parseManualAddress, DEFAULT_PORT } from './roomCode';
import { projectForPlayer, findForbiddenKeys, generateShortCode, type Dict } from './policy';
import { rememberRoom, saveProfile, loadProfile } from './profileStore';

export type Platform = 'android' | 'html5';

export interface SimState {
  gmPlatform: Platform;
  playerPlatform: Platform;
  gmActive: boolean;
  gmRoomName: string;
  gmDisplayName: string;
  roomIp: string;
  bindPort: number;
  roomCode: string;
  shortCode: string;
  candidateCodes: { ip: string; code: string }[];
  privateLobby: Dict | null; // GM-side authoritative CampaignState
  playerConnected: boolean;
  playerView: Dict | null;   // player-side STATE_SNAPSHOT_PLAYER payload ONLY
  playerSeatId: string | null;
  playerToken: string;
  seq: number;
  playerToasts: string[];
  gmStatus: string;
  gmStatusErr: boolean;
  playerStatus: string;
  playerStatusErr: boolean;
  audit: string[];
  peerCounter: number;
}

export const INITIAL_SIM: SimState = {
  gmPlatform: 'android',
  playerPlatform: 'html5',
  gmActive: false,
  gmRoomName: 'TableChronicle Room',
  gmDisplayName: 'Game Master',
  roomIp: '192.168.43.1',
  bindPort: DEFAULT_PORT,
  roomCode: '',
  shortCode: '',
  candidateCodes: [],
  privateLobby: null,
  playerConnected: false,
  playerView: null,
  playerSeatId: null,
  playerToken: '',
  seq: 0,
  playerToasts: [],
  gmStatus: 'Not hosting yet. Tap "Create a Room (GM)" to open a LAN room.',
  gmStatusErr: false,
  playerStatus: 'Not connected. Enter the GM\'s 8-character code.',
  playerStatusErr: false,
  audit: [],
  peerCounter: 2000,
};

const cleanText = (raw: string, max: number, fallback: string): string => {
  const cleaned = raw.replace(/[\u0000-\u001f]/g, '').trim().slice(0, max);
  return cleaned || fallback;
};

function pushAudit(state: SimState, line: string): string[] {
  return [...state.audit, line].slice(-12);
}

export function hostRoomTransition(s: SimState, opts?: { platform?: Platform; ip?: string; roomName?: string; gmName?: string }): SimState {
  const platform = opts?.platform ?? s.gmPlatform;
  if (platform === 'html5') {
    const msg = 'Browsers cannot host socket servers (HTML5 security sandbox blocks listening ports). Host from the Android APK or a desktop build, then join from this browser using Join a Room.';
    return {
      ...s,
      gmActive: false,
      privateLobby: null,
      gmStatus: msg,
      gmStatusErr: true,
      audit: pushAudit(s, 'HTML5 host_room() -> ERR_UNAVAILABLE (browser sandbox blocks listening sockets).'),
    };
  }

  const ip = opts?.ip ?? s.roomIp;
  const port = s.bindPort;
  const code = encode(ip, port) || 'R2M2-P088';
  const roomName = cleanText(opts?.roomName ?? s.gmRoomName, 48, 'TableChronicle Room');
  const gmName = cleanText(opts?.gmName ?? s.gmDisplayName, 32, 'Game Master');

  // Mirrors _build_campaign_fixture() in networking/net_session.gd (CampaignState v1.0.0)
  const gmSeat: Dict = {
    seat_id: 'gm_host', peer_id: 1, player_name: gmName,
    character_id: null, figurine_entity_id: null, connected: true, ready: true, peer_token_hash: null,
  };
  const mkMap = (id: string, pub: string, gmTitle: string, seed: number): Dict => ({
    map_id: id, schema_version: '1.0.0', scenario_template_id: 'dungeon', public_title: pub, gm_title: gmTitle,
    grid: { width_squares: 24, height_squares: 18, cell_size_ft: 5, fog_mode: 'fog_of_war', lights: [] },
    generator: { algorithm_id: 'rooms_corridors_loops_v1', procedural_seed: seed },
    terrain_layers: [],
  });
  const privateLobby: Dict = {
    schema_version: '1.0.0',
    campaign_id: 'camp_phase1_fx',
    session_meta: {
      campaign_id: 'camp_phase1_fx', title: roomName, status: 'active', active_map_id: 'map_dungeon_proto_01',
      round_number: 0, turn_index: 0, combat_mode: false,
      audio_state: { ambience_id: 'amb_dungeon_deep', master_volume: 0.8, muted: false },
    },
    preloaded_maps: [
      mkMap('gm_slot_1', 'Outer Halls', 'Goblin ambush — false shrine (UNREVEALED)', 90211),
      mkMap('gm_slot_2', 'Flooded Ossuary', 'Drowning crypt twist (UNREVEALED)', 90212),
      mkMap('gm_slot_3', 'Warden\'s Vault', 'Mimic treasure hall (UNREVEALED)', 90213),
    ],
    seats: [gmSeat],
    entities: [
      { entity_id: 'ent_door_1', kind: 'door', public_name: 'Oak Door', visibility: 'visible', size_squares: 1, pos: { x: 5, y: 11 }, conditions: [], hp: { current: 15, max: 15 }, gm_only: { notes: '', secret_hp_override: null, assigned_loot_ids: [], stat_block_overrides: {} }, inventory: [] },
      { entity_id: 'ent_goblin_1', kind: 'creature', public_name: 'Hooded Figure', gm_name: 'Goblin ambusher (HIDDEN)', visibility: 'hidden', size_squares: 1, pos: { x: 14, y: 6 }, conditions: [], hp: { current: 7, max: 7 }, gm_only: { notes: 'Surprise round', secret_hp_override: null, assigned_loot_ids: ['loot_signet_ring'], stat_block_overrides: {} }, inventory: [] },
      { entity_id: 'ent_chest_1', kind: 'loot_pile', public_name: 'Ironbound Chest', visibility: 'visible', size_squares: 1, pos: { x: 10, y: 4 }, conditions: [], hp: { current: 1, max: 1 }, gm_only: { notes: 'Poisoned signet ring (unrevealed)', secret_hp_override: null, assigned_loot_ids: ['loot_signet_ring'], stat_block_overrides: {} }, inventory: [{ public_label: 'Something glints inside' }] },
    ],
    chronicle_entries: [
      { id: 'chr_story_1', timestamp: new Date().toISOString(), channel: 'story', audience: 'all', payload: { author: 'GM', text: 'Session start: the party descends into the stone gatehouse.' }, undo_ref_id: null },
      { id: 'chr_gm_1', timestamp: new Date().toISOString(), channel: 'story', audience: 'gm_only', payload: { text: 'Secret: west brazier is the lever for the false wall.' }, undo_ref_id: null },
    ],
    gm_undo_stack: [],
    rules: { ruleset: 'dnd_5e_2024', homebrew_allowed: false, paused: false },
    dm_notes_global: 'GM fixture: hidden lever behind west brazier; mimic in vault hall.',
  };

  let next: SimState = {
    ...s,
    gmPlatform: platform,
    gmActive: true,
    gmRoomName: roomName,
    gmDisplayName: gmName,
    roomIp: ip,
    roomCode: code,
    shortCode: generateShortCode(),
    candidateCodes: [{ ip, code }],
    privateLobby,
    playerConnected: false,
    playerView: null,
    playerSeatId: null,
    gmStatus: `Hosting LAN room on port ${port} — share the room code.`,
    gmStatusErr: false,
    playerStatus: 'Not connected. Enter the GM\'s code.',
    playerStatusErr: false,
    audit: pushAudit(s, `host_room(${ip}:${port}) -> short code + routing code ${code}; dm_notes_global, preloaded_maps & gm_undo_stack kept in GM RAM.`),
  };
  next.audit = pushAudit(next, 'GM local backup written via SaveStore.export_campaign_local() (bundle_type=gm_backup_private, .tcjson).');
  rememberRoom(roomName, code, 'gm');
  return next;
}

export function leaveGmTransition(s: SimState): SimState {
  return {
    ...s,
    gmActive: false,
    privateLobby: null,
    roomCode: '',
    candidateCodes: [],
    gmStatus: 'Room closed.',
    gmStatusErr: false,
    playerConnected: false,
    playerView: null,
    playerSeatId: null,
    playerStatus: s.playerConnected ? "The GM closed the room (or left the Wi-Fi)." : 'Not connected. Enter the GM\'s 8-character code.',
    playerStatusErr: s.playerConnected,
    audit: pushAudit(s, 'leave_room(): closed WebSocket server; GM freed private_lobby.'),
  };
}

export function joinPlayerTransition(s: SimState, codeText: string, playerName: string, manualAddress: string): SimState {
  const cleanPName = cleanText(playerName, 32, 'Player');
  let targetIp = '';
  let targetPort = DEFAULT_PORT;
  let formatted = formatInput(codeText);
  const manual = manualAddress.trim() !== '';

  if (manual) {
    const parsed = parseManualAddress(manualAddress);
    if (!parsed.ok) {
      return { ...s, playerConnected: false, playerView: null, playerStatus: parsed.error, playerStatusErr: true };
    }
    targetIp = parsed.ip;
    targetPort = parsed.port;
  } else {
    const parsed = decode(codeText);
    if (!parsed.ok) {
      return {
        ...s, playerConnected: false, playerView: null,
        playerStatus: parsed.error, playerStatusErr: true,
        audit: pushAudit(s, `RoomCode.decode('${codeText}') failed locally on player device (CRC mismatch -> 0 packets sent).`),
      };
    }
    targetIp = parsed.ip;
    targetPort = parsed.port;
  }

  const url = `ws://${targetIp}:${targetPort}`;
  if (!s.gmActive || targetPort !== s.bindPort || (!manual && targetIp !== s.roomIp)) {
    return {
      ...s, playerConnected: false, playerView: null, playerSeatId: null,
      playerStatus: `Could not connect to GM at ${url}. Same Wi-Fi/hotspot? Room open on GM? (Start GM room first.)`,
      playerStatusErr: true,
      audit: pushAudit(s, `Client WebSocket create_client("${url}") -> connection failed (no reachable simulated GM).`),
    };
  }

  // Socket connected -> quarantine (0 state packets) -> _c2s_hello check
  const codeMatches = s.candidateCodes.some((c) => c.code === formatted) || formatted === s.roomCode;
  if (!manual && !codeMatches) {
    return {
      ...s, playerConnected: false, playerView: null, playerSeatId: null,
      playerStatus: 'Room code does not match this room. Re-check the 8 characters on the GM\'s screen.',
      playerStatusErr: true,
      audit: pushAudit(s, 'Server rejected _c2s_hello: room_code mismatch (sent only _s2c_join_rejected, then closed socket).'),
    };
  }

  if (!s.privateLobby) {
    return { ...s, playerConnected: false, playerView: null, playerStatus: 'GM room state unavailable.', playerStatusErr: true };
  }

  const nextPeer = s.peerCounter + 1;
  const seatId = `seat_${nextPeer}`;
  const prevSeats = Array.isArray(s.privateLobby.seats) ? (s.privateLobby.seats as Dict[]) : [];
  const withoutOld = prevSeats.filter((x) => String(x.seat_id) !== seatId);
  const token = Array.from({ length: 32 }, () => '0123456789abcdef'[Math.floor(Math.random() * 16)]).join('');
  const playerSeat: Dict = {
    seat_id: seatId, peer_id: nextPeer, player_name: cleanPName,
    character_id: null, figurine_entity_id: `ent_fig_${seatId}`, connected: true, ready: false,
    peer_token_hash: 'sha256(' + token.slice(0, 6) + '…)',
  };
  const nextPrivate: Dict = { ...s.privateLobby, seats: [...withoutOld, playerSeat] };
  const view = projectForPlayer(nextPrivate, seatId);
  const violations = findForbiddenKeys(view);
  if (violations.length > 0) {
    return { ...s, playerStatus: 'PacketPolicy blocked outgoing packet!', playerStatusErr: true };
  }

  saveProfile({ ...loadProfile(), display_name: cleanPName });
  rememberRoom(s.gmRoomName, s.roomCode, 'player');

  let next: SimState = {
    ...s,
    privateLobby: nextPrivate,
    playerConnected: true,
    playerView: view,
    playerSeatId: seatId,
    playerToken: token,
    seq: s.seq + 2,
    playerToasts: [],
    playerStatus: `Joined ${s.gmRoomName}!`,
    playerStatusErr: false,
    peerCounter: nextPeer,
    gmStatus: `Hosting LAN room on port ${s.bindPort} — ${withoutOld.length + 1} player(s) seated.`,
    audit: pushAudit(s, `${cleanPName} passed HELLO_JOIN via ${url}; WELCOME(peer_token, single audience) + STATE_SNAPSHOT_PLAYER sent via rpc_id(${nextPeer}).`),
  };
  next.audit = pushAudit(next, 'Snapshot built by project_for_player() allowlist; GM CampaignState NOT present in player state.');
  return next;
}

export function setReadyTransition(s: SimState): SimState {
  if (!s.playerConnected || !s.privateLobby || !s.playerSeatId) return s;
  const seats = Array.isArray(s.privateLobby.seats) ? (s.privateLobby.seats as Dict[]) : [];
  let nowReady = false;
  const nextSeats = seats.map((seat) => {
    if (String(seat.seat_id) === s.playerSeatId) {
      nowReady = !Boolean(seat.ready);
      return { ...seat, ready: nowReady }; // server trusts transport sender only
    }
    return seat;
  });
  const nextPrivate: Dict = { ...s.privateLobby, seats: nextSeats };
  return {
    ...s,
    privateLobby: nextPrivate,
    playerView: projectForPlayer(nextPrivate, s.playerSeatId ?? ''),
    seq: s.seq + 1,
    audit: pushAudit(s, `SET_READY envelope from sender ${s.peerCounter} -> validated (not paused) -> STATE_SNAPSHOT_PLAYER rebroadcast (seq ${s.seq + 1}).`),
  };
}

export function gmHiddenRollTransition(s: SimState): SimState {
  if (!s.gmActive || !s.privateLobby) return s;
  const total = 1 + Math.floor(Math.random() * 20) + 4;
  const entry = { id: 'chr_hr_' + Date.now(), timestamp: new Date().toISOString(), channel: 'rolls', audience: 'gm_only', payload: { author: 'GM', expr: '1d20+4', rolls: [total - 4], total, label: 'Secret Perception vs party' }, undo_ref_id: null };
  const camp: Dict = { ...s.privateLobby, chronicle_entries: [...(s.privateLobby.chronicle_entries as Dict[]), entry] };
  const toastLine = "ROLL_TOAST {kind:'gm_hidden', display:'DM rolled', total:null, breakdown:null}";
  return {
    ...s, privateLobby: camp, seq: s.seq + 1,
    playerToasts: s.playerConnected ? [...s.playerToasts, toastLine].slice(-6) : s.playerToasts,
    audit: pushAudit(s, `GM hidden roll 1d20+4 = ${total}. Full values -> audience 'gm_only' chronicle; players got ROLL_TOAST with NO die values.`),
  };
}

export function gmPublicRollTransition(s: SimState): SimState {
  if (!s.gmActive || !s.privateLobby) return s;
  const roll = 1 + Math.floor(Math.random() * 20);
  const entry = { id: 'chr_pr_' + Date.now(), timestamp: new Date().toISOString(), channel: 'rolls', audience: 'all', payload: { author: s.gmDisplayName, expr: '1d20', rolls: [roll], total: roll, label: 'Omen check' }, undo_ref_id: null };
  const camp: Dict = { ...s.privateLobby, chronicle_entries: [...(s.privateLobby.chronicle_entries as Dict[]), entry] };
  return {
    ...s, privateLobby: camp, seq: s.seq + 1,
    playerView: s.playerConnected && s.playerSeatId ? projectForPlayer(camp, s.playerSeatId) : s.playerView,
    playerToasts: s.playerConnected ? [...s.playerToasts, `ROLL_TOAST {kind:'public', display:'${s.gmDisplayName} rolled 1d20', total:${roll}}`].slice(-6) : s.playerToasts,
    audit: pushAudit(s, `GM public roll 1d20 = ${roll} -> ROLL_TOAST(public) + CHRONICLE_APPEND (audience all).`),
  };
}

export function setPausedTransition(s: SimState): SimState {
  if (!s.gmActive || !s.privateLobby) return s;
  const nowPaused = !Boolean((s.privateLobby.rules as Dict).paused);
  const camp: Dict = {
    ...s.privateLobby,
    rules: { ...(s.privateLobby.rules as Dict), paused: nowPaused },
    session_meta: { ...(s.privateLobby.session_meta as Dict), status: nowPaused ? 'paused' : 'active' },
  };
  return {
    ...s, privateLobby: camp, seq: s.seq + 1,
    playerView: s.playerConnected && s.playerSeatId ? projectForPlayer(camp, s.playerSeatId) : s.playerView,
    playerStatus: s.playerConnected ? (nowPaused ? 'Room PAUSED — your action intents are rejected server-side.' : `Joined ${s.gmRoomName}!`) : s.playerStatus,
    playerStatusErr: s.playerConnected ? nowPaused : s.playerStatusErr,
    audit: pushAudit(s, `GM set paused=${nowPaused} -> COMBAT_SYNC broadcast; server now ${nowPaused ? 'rejects' : 'accepts'} mutation intents.`),
  };
}

export function playerRollTransition(s: SimState): SimState {
  if (!s.playerConnected || !s.privateLobby || !s.playerSeatId) return s;
  if (Boolean((s.privateLobby.rules as Dict).paused)) {
    return { ...s, audit: pushAudit(s, 'INTENT_ROLL rejected: room paused (server-side check).') };
  }
  const mine = (s.privateLobby.seats as Dict[]).find((x) => String(x.seat_id) === s.playerSeatId);
  const author = mine ? String(mine.player_name) : 'Player';
  const roll = 1 + Math.floor(Math.random() * 20);
  const entry = { id: 'chr_ir_' + Date.now(), timestamp: new Date().toISOString(), channel: 'rolls', audience: 'all', payload: { author, expr: '1d20', rolls: [roll], total: roll, label: 'open roll' }, undo_ref_id: null };
  const camp: Dict = { ...s.privateLobby, chronicle_entries: [...(s.privateLobby.chronicle_entries as Dict[]), entry] };
  return {
    ...s, privateLobby: camp, seq: s.seq + 1,
    playerView: projectForPlayer(camp, s.playerSeatId),
    playerToasts: [...s.playerToasts, `ROLL_TOAST {kind:'public', display:'${author} rolled 1d20', total:${roll}} (rolled on GM)`].slice(-6),
    audit: pushAudit(s, `INTENT_ROLL from ${author} -> validated -> rolled on GM RNG: 1d20 = ${roll} -> ROLL_TOAST + CHRONICLE_APPEND (seq ${s.seq + 1}).`),
  };
}

export function playerTalkTransition(s: SimState, text: string): SimState {
  if (!s.playerConnected || !s.privateLobby || !s.playerSeatId || !text.trim()) return s;
  const mine = (s.privateLobby.seats as Dict[]).find((x) => String(x.seat_id) === s.playerSeatId);
  const author = mine ? String(mine.player_name) : 'Player';
  const entry = { id: 'chr_tt_' + Date.now(), timestamp: new Date().toISOString(), channel: 'table_talk', audience: 'all', payload: { author, text: text.trim() }, undo_ref_id: null };
  const camp: Dict = { ...s.privateLobby, chronicle_entries: [...(s.privateLobby.chronicle_entries as Dict[]), entry] };
  return {
    ...s, privateLobby: camp, seq: s.seq + 1,
    playerView: projectForPlayer(camp, s.playerSeatId),
    audit: pushAudit(s, `TABLE_TALK from ${author} -> chronicle (audience all, seq ${s.seq + 1}).`),
  };
}

export function resetSimTransition(): SimState {
  return INITIAL_SIM;
}

export function useRoomSimulator() {
  const [sim, setSim] = useState<SimState>(INITIAL_SIM);
  return {
    sim,
    setGmPlatform: (platform: Platform) => setSim((prev) => ({ ...prev, gmPlatform: platform })),
    setPlayerPlatform: (playerPlatform: Platform) => setSim((prev) => ({ ...prev, playerPlatform })),
    hostGm: (opts?: { platform?: Platform; ip?: string; roomName?: string; gmName?: string }) =>
      setSim((prev) => hostRoomTransition(prev, opts)),
    leaveGm: () => setSim((prev) => leaveGmTransition(prev)),
    joinPlayer: (code: string, name: string, manual?: string) =>
      setSim((prev) => joinPlayerTransition(prev, code, name, manual ?? '')),
    toggleReady: () => setSim((prev) => setReadyTransition(prev)),
    gmHiddenRoll: () => setSim((prev) => gmHiddenRollTransition(prev)),
    gmPublicRoll: () => setSim((prev) => gmPublicRollTransition(prev)),
    togglePause: () => setSim((prev) => setPausedTransition(prev)),
    playerRoll: () => setSim((prev) => playerRollTransition(prev)),
    playerTalk: (text: string) => setSim((prev) => playerTalkTransition(prev, text)),
    resetAll: () => setSim(resetSimTransition()),
    applyTx: (fn: (s: SimState) => SimState) => setSim((prev) => fn(prev)),
    leavePlayerOnly: () =>
      setSim((prev) => ({
        ...prev,
        playerConnected: false,
        playerView: null,
        playerSeatId: null,
        playerStatus: 'Left room.',
        playerStatusErr: false,
        privateLobby: prev.privateLobby
          ? { ...prev.privateLobby, seats: (prev.privateLobby.seats as Dict[]).filter((x) => String(x.seat_id) !== prev.playerSeatId) }
          : prev.privateLobby,
      })),
  };
}
