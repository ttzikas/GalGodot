// Local preview profile persistence (mirrors user://save_data/profile.json non-secret fields).

const KEY = 'tablechronicle_phase1_preview_profile_v1';

export interface RecentRoom {
  room_name: string;
  room_code: string;
  last_role: string;
  played_at: string;
}

export interface PreviewProfile {
  display_name: string;
  gm_name: string;
  room_name_default: string;
  audio: { master_volume: number; muted: boolean };
  language: string;
  recent_rooms: RecentRoom[];
}

export function defaultProfile(): PreviewProfile {
  return {
    display_name: 'Bryn',
    gm_name: 'Game Master',
    room_name_default: 'TableChronicle Room',
    audio: { master_volume: 0.8, muted: false },
    language: 'en',
    recent_rooms: [],
  };
}

export function loadProfile(): PreviewProfile {
  try {
    const raw = localStorage.getItem(KEY);
    if (!raw) return defaultProfile();
    const parsed = JSON.parse(raw) as Partial<PreviewProfile>;
    const base = defaultProfile();
    return {
      ...base,
      ...parsed,
      display_name: String(parsed.display_name || base.display_name).slice(0, 32),
      recent_rooms: Array.isArray(parsed.recent_rooms) ? parsed.recent_rooms.slice(0, 8) : [],
    };
  } catch {
    return defaultProfile();
  }
}

export function saveProfile(p: PreviewProfile): void {
  try {
    localStorage.setItem(KEY, JSON.stringify(p));
  } catch {
    // Storage disabled — keep preview session in memory.
  }
}

export function rememberRoom(roomName: string, roomCode: string, role: string): void {
  const p = loadProfile();
  const next: RecentRoom = { room_name: roomName, room_code: roomCode, last_role: role, played_at: new Date().toISOString() };
  const rest = p.recent_rooms.filter((r) => r.room_code !== roomCode);
  p.recent_rooms = [next, ...rest].slice(0, 8);
  saveProfile(p);
}
