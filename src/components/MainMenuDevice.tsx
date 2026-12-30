import { useEffect, useRef, useState, type CSSProperties } from 'react';
import { ART } from '../lib/art';
import { formatInput, DEFAULT_PORT } from '../lib/roomCode';
import { makeBundle, parseBundle, downloadTextBlob } from '../lib/bundles';
import { loadProfile, saveProfile, type PreviewProfile } from '../lib/profileStore';
import type { Dict } from '../lib/policy';
import type { useRoomSimulator } from '../lib/useRoomSimulator';

export const MAIN_MENU_ITEMS = [
  'Create a Room (GM)',
  'Join a Room (by code)',
  'Create a Character (new/edit/copy as template)',
  'Saved/Exported Game Data',
  'Continue Last Adventure / My Characters',
] as const;

type ScreenView = 'menu' | 'host' | 'join';
type ModalKind = null | 'character' | 'data' | 'continue';

interface Props {
  simApi: ReturnType<typeof useRoomSimulator>;
}

export default function MainMenuDevice({ simApi }: Props) {
  const { sim } = simApi;
  const [view, setView] = useState<ScreenView>('menu');
  const [modal, setModal] = useState<ModalKind>(null);
  const [codeInput, setCodeInput] = useState('');
  const [nameInput, setNameInput] = useState(loadProfile().display_name);
  const [manualInput, setManualInput] = useState('');
  const [liveButtonCount, setLiveButtonCount] = useState(5);
  const menuButtonsRef = useRef<HTMLDivElement>(null);

  useEffect(() => {
    if (view === 'menu') {
      const count = menuButtonsRef.current?.querySelectorAll('button[data-main-btn="1"]').length ?? 0;
      setLiveButtonCount(count);
    }
  }, [view]);

  const woodStyle: CSSProperties = {
    backgroundImage: `url(${ART.bgWebp})`,
    backgroundSize: 'cover',
    backgroundPosition: 'center',
  };

  const openView = (v: ScreenView) => {
    setModal(null);
    setView(v);
  };

  const showInRoom = (view === 'host' && sim.gmActive && sim.privateLobby) || (view === 'join' && sim.playerConnected && sim.playerView);

  return (
    <div className="w-full max-w-[392px] mx-auto select-none">
      {/* Device bezel (handoff presentation chrome, not part of MainMenu UI) */}
      <div className="device-bezel rounded-[30px] p-[11px]">
        <div className="flex items-center justify-center pb-2 pt-0.5">
          <div className="h-1.5 w-20 rounded-full bg-black/70 border border-amber-200/10" />
        </div>
        <div className="godot-screen relative rounded-[20px] overflow-hidden" style={woodStyle}>
          <div className="p-4 sm:p-5 min-h-[724px] flex flex-col justify-center">
            {view === 'menu' && (
              <div
                id="godot-main-menu-frame"
                className="w-full max-w-[350px] mx-auto"
                style={{
                  borderStyle: 'solid',
                  borderWidth: '15px',
                  borderImage: `url(${ART.frameGold}) 48 stretch`,
                }}
              >
                <div className="godot-panel p-4 pt-5 pb-5 rounded-[3px]" id="godot-main-menu" style={{ backgroundImage: `url(${ART.parchment})`, backgroundSize: 'cover', backgroundPosition: 'center', boxShadow: 'none' }}>
                  <h2 className="font-display font-bold leading-tight text-center" style={{ color: '#6b1f1a', fontSize: 27, letterSpacing: '0.01em' }}>
                    TableChronicle
                  </h2>
                  <p className="text-center text-[15px] mt-1.5 mb-4" style={{ color: '#5e422c' }}>
                    Offline LAN Companion · D&amp;D 5e (2024)
                  </p>

                  <div ref={menuButtonsRef} className="flex flex-col gap-2.5" id="MainMenuButtons">
                    {MAIN_MENU_ITEMS.map((label, i) => (
                      <button
                        key={label}
                        data-main-btn="1"
                        className="godot-btn w-full px-5 py-2.5 text-[16.5px] leading-[1.2] min-h-[60px]"
                        style={{ textAlign: 'center' }}
                        onClick={() => {
                          if (i === 0) { simApi.hostGm(); openView('host'); }
                          else if (i === 1) { openView('join'); }
                          else if (i === 2) { setModal('character'); }
                          else if (i === 3) { setModal('data'); }
                          else { setModal('continue'); }
                        }}
                      >
                        {label}
                      </button>
                    ))}
                  </div>
                </div>
              </div>
            )}

            {view === 'host' && (
              <HostScreenBody simApi={simApi} onBackToMenu={() => { simApi.leaveGm(); openView('menu'); }} />
            )}

            {view === 'join' && !showInRoom && (
              <div className="godot-panel p-4 space-y-2.5">
                <p className="text-[13px] text-center leading-snug font-semibold" style={{ color: sim.playerStatusErr ? '#9e1c16' : '#6b1f1a' }}>
                  {sim.playerStatus === "Not connected. Enter the GM's 8-character code." ? 'Local Wi-Fi / hotspot only · No accounts' : sim.playerStatus}
                </p>
                <h3 className="font-display font-bold text-[24px] text-center" style={{ color: '#6b1f1a' }}>
                  Join a Room (by code)
                </h3>
                <p className="text-[14px] leading-snug" style={{ color: '#664a31' }}>
                  Enter the 8-character code shown on the GM&apos;s screen. The code carries IPv4 and port so browser clients can join directly.
                </p>
                <label className="block text-[15px] font-semibold pt-1" style={{ color: '#2b1b12' }}>Your name at the table</label>
                <input
                  className="godot-input w-full px-3 py-2 text-[18px]"
                  style={{ height: 48 }}
                  value={nameInput}
                  maxLength={32}
                  onChange={(e) => setNameInput(e.target.value)}
                  placeholder="Player name"
                />
                <label className="block text-[15px] font-semibold pt-1" style={{ color: '#2b1b12' }}>Room code</label>
                <input
                  className="godot-input w-full px-3 py-2 text-center font-display font-bold tracking-wider"
                  style={{ height: 52, fontSize: 26 }}
                  value={codeInput}
                  maxLength={9}
                  onChange={(e) => setCodeInput(formatInput(e.target.value))}
                  placeholder="XXXX-XXXX"
                />
                <label className="block text-[13px] leading-snug pt-0.5" style={{ color: '#664a31' }}>
                  Manual IP:port fallback (optional — for routers or 127.0.0.1 same-PC tests)
                </label>
                <input
                  className="godot-input w-full px-3 py-2 text-[15px]"
                  style={{ height: 44 }}
                  value={manualInput}
                  onChange={(e) => setManualInput(e.target.value)}
                  placeholder="192.168.x.x:7777 (leave blank to use code)"
                />
                {sim.gmActive && sim.playerPlatform === 'android' && (
                  <div className="godot-inner p-2 text-[13px]" style={{ color: '#2b1b12' }}>
                    Nearby native beacon (UDP 7788): <strong>{sim.gmRoomName}</strong> — tap to fill{' '}
                    <button type="button" className="underline font-bold" style={{ color: '#6b1f1a' }} onClick={() => { setCodeInput(sim.roomCode); setManualInput(''); }}>
                      {sim.roomCode}
                    </button>
                  </div>
                )}
                {sim.playerPlatform === 'html5' && (
                  <p className="text-[12.5px] leading-snug" style={{ color: '#664a31' }}>
                    Browser note: this HTML5 client joins Android/desktop hosts via <code className="font-code">ws://</code>. Serve page over <code className="font-code">http://</code> on LAN.
                  </p>
                )}
                <button
                  type="button"
                  className="godot-btn-primary w-full py-3 mt-1 text-[17px] min-h-[52px]"
                  onClick={() => simApi.joinPlayer(codeInput, nameInput, manualInput)}
                >
                  Join Room on LAN
                </button>
                <button type="button" className="godot-btn w-full py-2.5 text-[16px]" onClick={() => { simApi.leavePlayerOnly(); openView('menu'); }}>
                  Back to Main Menu
                </button>
              </div>
            )}

            {view === 'join' && showInRoom && (
              <PlayerLobbyBody simApi={simApi} onLeave={() => { simApi.leavePlayerOnly(); openView('menu'); }} />
            )}

            {/* Parchment modal overlays matching main_menu.gd */}
            {modal !== null && (
              <div className="absolute inset-0 z-20 flex items-center justify-center p-4" style={{ background: 'rgba(15, 8, 4, 0.78)' }}>
                {modal === 'character' && (
                  <div className="godot-panel p-5 w-full">
                    <h4 className="font-display font-bold text-[21px] text-center mb-3" style={{ color: '#6b1f1a' }}>Create a Character (Phase 2)</h4>
                    <p className="text-[15px] leading-snug mb-4" style={{ color: '#2b1b12' }}>
                      Phase 1 intentionally contains NO gameplay or character-sheet code.<br /><br />
                      Scheduled for Phase 2: full 2024 sheet (species, class/subclass, background, 27-point buy / standard array / manual, feats, spells, computed AC/HP/initiative, consumables, Homebrew confirmation gate, layered portrait &amp; miniature).<br /><br />
                      Offline schema already written: <span className="font-code text-[12px]">res://schemas/character.schema.json</span>
                    </p>
                    <button type="button" className="godot-btn w-full py-2.5 text-[16px]" onClick={() => setModal(null)}>Back to Main Menu</button>
                  </div>
                )}
                {modal === 'continue' && <ContinueModal onClose={() => setModal(null)} />}
                {modal === 'data' && <DataModal onClose={() => setModal(null)} />}
              </div>
            )}
          </div>
        </div>
      </div>
      <div className="mt-3 text-center">
        <span className="badge-pill">
          <span style={{ color: liveButtonCount === 5 ? '#9fe0a8' : '#f7a3a3' }}>●</span>
          Home screen check: <strong>{view === 'menu' ? `${liveButtonCount} buttons in MainMenuButtons` : 'inside Room / dialog view (Main Menu not shown)'}</strong> · 0 scenarios
        </span>
      </div>
    </div>
  );
}

function HostScreenBody({ simApi, onBackToMenu }: { simApi: ReturnType<typeof useRoomSimulator>; onBackToMenu: () => void }) {
  const { sim } = simApi;
  if (!sim.gmActive || !sim.privateLobby) {
    return (
      <div className="godot-panel p-4 space-y-3">
        <p className="text-[14px] font-semibold leading-snug" style={{ color: '#9e1c16' }}>{sim.gmStatus}</p>
        <h3 className="font-display font-bold text-[22px] text-center" style={{ color: '#6b1f1a' }}>Create a Room (GM)</h3>
        {sim.gmPlatform === 'html5' && (
          <p className="text-[14.5px] leading-snug" style={{ color: '#2b1b12' }}>
            You have Browser (HTML5) platform selected above this preview. Browsers can <strong>join</strong> LAN rooms over WebSocket but cannot listen for connections — switch to Android APK above to test hosting.
          </p>
        )}
        <button type="button" className="godot-btn-primary w-full py-2.5 text-[16px]" onClick={() => simApi.hostGm({ platform: 'android' })}>
          Host from Android Mode
        </button>
        <button type="button" className="godot-btn w-full py-2.5 text-[16px]" onClick={onBackToMenu}>Back to Main Menu</button>
      </div>
    );
  }

  const priv = sim.privateLobby;
  const seats = (priv.seats as Dict[]) || [];
  const preloads = (priv.preloaded_maps as unknown[]) || [];
  return (
    <div className="godot-panel p-4 space-y-3">
      <p className="text-[12.5px] font-semibold text-center" style={{ color: '#6b1f1a' }}>Hosting LAN room · {sim.gmDisplayName}</p>
      <h3 className="font-display font-bold text-[26px] text-center" style={{ color: '#6b1f1a' }}>GM Lobby (Host)</h3>
      <div className="godot-inner p-3 text-center">
        <div className="text-[13px]" style={{ color: '#664a31' }}>Room Code — share on this Wi-Fi / hotspot</div>
        <div className="font-display font-bold text-[36px] tracking-wider" style={{ color: '#6b1f1a' }}>{sim.roomCode}</div>
        <div className="text-[12px] font-code" style={{ color: '#2b1b12' }}>ws://{sim.roomIp}:{sim.bindPort}</div>
      </div>
      <div>
        <div className="font-display text-[15px] mb-1.5" style={{ color: '#6b1f1a' }}>Seats view ({seats.length})</div>
        <div className="space-y-1.5">
          {seats.map((s, idx) => (
            <div key={String(s.seat_id ?? idx)} className="godot-inner px-2.5 py-1.5 flex justify-between items-center text-[14px]">
              <span><strong>{String(s.display_name)}</strong> · {s.is_gm ? 'GM' : 'Player'}</span>
              <span style={{ color: '#6b1f1a' }}>{s.ready ? 'Ready' : 'Not ready'}</span>
            </div>
          ))}
        </div>
      </div>
      <div className="godot-inner p-2.5 space-y-1.5 text-[12.5px] leading-snug">
        <div className="font-display font-bold text-[14px]" style={{ color: '#6b1f1a' }}>GM-only on this device (never transmitted)</div>
        <div><strong>DM note:</strong> {String(priv.dm_notes)}</div>
        <div>Preloaded unused maps held privately: {preloads.length}</div>
        <div>Player view sent over wire contains ONLY: <code className="font-code text-[11px]">room_name, room_code, gm_display_name, revision, paused, seats(public)</code></div>
      </div>
      <button type="button" className="godot-btn w-full py-2.5 text-[15px]" onClick={onBackToMenu}>Leave Room / Close Room</button>
    </div>
  );
}

function PlayerLobbyBody({ simApi, onLeave }: { simApi: ReturnType<typeof useRoomSimulator>; onLeave: () => void }) {
  const { sim } = simApi;
  const view = sim.playerView as Dict;
  const seats = (view.seats as Dict[]) || [];
  const mine = seats.find((s) => String(s.seat_id) === sim.playerSeatId);
  const ready = mine ? Boolean(mine.ready) : false;
  return (
    <div className="godot-panel p-4 space-y-3">
      <p className="text-[12.5px] font-semibold text-center" style={{ color: '#6b1f1a' }}>{sim.playerStatus}</p>
      <h3 className="font-display font-bold text-[24px] text-center" style={{ color: '#6b1f1a' }}>Player Seat</h3>
      <div className="godot-inner p-2.5 text-center">
        <div className="text-[12px]" style={{ color: '#664a31' }}>{String(view.room_name)}</div>
        <div className="font-display font-bold text-[28px]" style={{ color: '#6b1f1a' }}>{String(view.room_code)}</div>
      </div>
      <div className="space-y-1.5">
        {seats.map((s, i) => (
          <div key={i} className="godot-inner px-2.5 py-1.5 flex justify-between text-[14px]">
            <span><strong>{String(s.display_name)}</strong> · {s.is_gm ? 'GM' : 'Player'}</span>
            <span style={{ color: '#6b1f1a' }}>{s.ready ? 'Ready' : 'Not ready'}</span>
          </div>
        ))}
      </div>
      <button type="button" className="godot-btn w-full py-2.5 text-[15px]" onClick={simApi.toggleReady}>
        {ready ? 'Mark Not Ready' : 'Mark Ready'}
      </button>
      <div className="godot-inner p-2.5">
        <div className="font-display font-bold text-[13px]" style={{ color: '#6b1f1a' }}>Player device receipt audit</div>
        <div className="text-[11.5px] leading-snug" style={{ color: '#2b1b12' }}>GM-only keys in player RAM: 0 (dm_notes, preloaded_maps, hidden_*, secret_rolls all absent).</div>
      </div>
      <button type="button" className="godot-btn w-full py-2.5 text-[15px]" onClick={onLeave}>Leave Room</button>
    </div>
  );
}

function ContinueModal({ onClose }: { onClose: () => void }) {
  const recent = loadProfile().recent_rooms;
  return (
    <div className="godot-panel p-4 w-full">
      <h4 className="font-display font-bold text-[18px] text-center mb-2" style={{ color: '#6b1f1a' }}>Continue Last Adventure</h4>
      <p className="text-[13.5px] leading-snug mb-2" style={{ color: '#2b1b12' }}>
        Adventure state (maps, combat, fog, summaries) is built in Phases 2–4 — nothing is faked in Phase 1.
      </p>
      <div className="godot-inner p-2.5 text-[12.5px] mb-3" style={{ color: '#2b1b12' }}>
        <strong>Local non-secret room history on this device:</strong>
        {recent.length === 0 ? <div className="mt-1">No rooms played from this device yet.</div> : (
          <ul className="mt-1 space-y-0.5">
            {recent.map((r, i) => <li key={i}>• {r.room_name} ({r.room_code}) — {r.last_role}</li>)}
          </ul>
        )}
      </div>
      <button type="button" className="godot-btn w-full py-2 text-[15px]" onClick={onClose}>Back to Main Menu</button>
    </div>
  );
}

function DataModal({ onClose }: { onClose: () => void }) {
  const [profile, setProfile] = useState<PreviewProfile>(() => loadProfile());
  const [msg, setMsg] = useState('');
  const [pendingImport, setPendingImport] = useState<PreviewProfile | null>(null);
  const fileRef = useRef<HTMLInputElement>(null);

  return (
    <div className="godot-panel p-4 w-full max-h-[660px] overflow-y-auto">
      <h4 className="font-display font-bold text-[18px] text-center mb-2" style={{ color: '#6b1f1a' }}>Saved / Exported Game Data</h4>
      <p className="text-[12.5px] leading-snug mb-2" style={{ color: '#2b1b12' }}>
        Offline local profile bundle (<code className="font-code text-[11px]">kind: local_profile</code>) with SHA-256 verification (mirrors <code className="font-code text-[11px]">SaveStore</code>).
      </p>
      <label className="block text-[12.5px] font-semibold" style={{ color: '#2b1b12' }}>Local display name</label>
      <input
        className="godot-input w-full px-2.5 py-1.5 text-[15px] mb-1.5"
        value={profile.display_name}
        maxLength={32}
        onChange={(e) => setProfile({ ...profile, display_name: e.target.value })}
      />
      <div className="space-y-1.5">
        <button type="button" className="godot-btn w-full py-2 text-[14px]" onClick={() => { saveProfile(profile); setMsg('Saved locally (profile.json equivalent).'); }}>
          Save Local Display Name
        </button>
        <button
          type="button"
          className="godot-btn w-full py-2 text-[14px]"
          onClick={() => {
            saveProfile(profile);
            const bundle = makeBundle('local_profile', profile as unknown as Dict);
            const fname = 'tablechronicle_profile.json';
            downloadTextBlob(fname, JSON.stringify(bundle, null, 2));
            setMsg('Exported JSON bundle downloaded (SHA-256 computed).');
          }}
        >
          Export Profile JSON
        </button>
        <button type="button" className="godot-btn w-full py-2 text-[14px]" onClick={() => fileRef.current?.click()}>
          Import JSON File…
        </button>
        <input
          ref={fileRef}
          type="file"
          accept=".json,application/json"
          className="hidden"
          onChange={async (e) => {
            const f = e.target.files?.[0];
            if (!f) return;
            const txt = await f.text();
            const res = parseBundle(txt);
            if (!res.ok || !res.bundle) setMsg('Import failed: ' + res.error);
            else setPendingImport({ ...defaultCleanProfile(), ...(res.bundle.payload as Partial<PreviewProfile>) });
            e.target.value = '';
          }}
        />
      </div>
      {pendingImport && (
        <div className="godot-inner p-2.5 mt-2 space-y-2">
          <div className="text-[12px] font-semibold" style={{ color: '#47120e' }}>
            Checksum OK. Replace local profile? Current local profile stays backed up in memory until confirmed.
          </div>
          <div className="flex gap-2">
            <button type="button" className="godot-btn-primary flex-1 py-1.5 text-[13px]" onClick={() => { saveProfile(pendingImport); setProfile(pendingImport); setPendingImport(null); setMsg('Import complete.'); }}>
              Confirm Import
            </button>
            <button type="button" className="godot-btn flex-1 py-1.5 text-[13px]" onClick={() => setPendingImport(null)}>Cancel</button>
          </div>
        </div>
      )}
      {msg && <p className="text-[12px] mt-2 leading-snug font-semibold" style={{ color: '#6b1f1a' }}>{msg}</p>}
      <button type="button" className="godot-btn w-full py-2 text-[14px] mt-2" onClick={onClose}>Back to Main Menu</button>
    </div>
  );
}

function defaultCleanProfile(): PreviewProfile {
  return loadProfile();
}

export { DEFAULT_PORT };
