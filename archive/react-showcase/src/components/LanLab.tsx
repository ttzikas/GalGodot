import { useState, type CSSProperties } from 'react';
import { ART } from '../lib/art';
import { formatInput, DEFAULT_PORT } from '../lib/roomCode';
import { findForbiddenKeys, type Dict } from '../lib/policy';
import { loadProfile } from '../lib/profileStore';
import { hostRoomTransition, joinPlayerTransition, type useRoomSimulator } from '../lib/useRoomSimulator';

const LIVE_TEST_LOG = `Host is listening. Joining with 8-character room code: FW00-0082
LAN_CLIENT_WELCOME_CLEAN seats=2
LAN_CLIENT_VERIFIED roundtrip ready=true over WebSocket; 0 secret keys on client
GM_HOST_STILL_HAS_DM_NOTES=true
LAN_HOST_VERIFIED
LIVE TWO-PROCESS LAN WEBSOCKET TEST PASSED (room code FW00-0082).`;

const woodCss: CSSProperties = {
  backgroundImage: `url(${ART.bgWebp})`,
  backgroundSize: 'cover',
  backgroundPosition: 'center',
};

export default function LanLab({ simApi }: { simApi: ReturnType<typeof useRoomSimulator> }) {
  const { sim } = simApi;
  const [gmName, setGmName] = useState('Game Master');
  const [roomName, setRoomName] = useState('TableChronicle Room');
  const [gmIp, setGmIp] = useState('192.168.43.1');
  const [pName, setPName] = useState(loadProfile().display_name || 'Bryn');
  const [codeInput, setCodeInput] = useState('');
  const [manualInput, setManualInput] = useState('');
  const [copied, setCopied] = useState(false);

  const handleTypo = () => {
    const base = sim.gmActive && sim.roomCode ? sim.roomCode : 'R2M2-P088';
    const plain = base.replace('-', '');
    const idx = 7;
    const repl = plain.charAt(idx) === '0' ? '1' : '0';
    const bad = plain.slice(0, idx) + repl + plain.slice(idx + 1);
    const badFormatted = bad.slice(0, 4) + '-' + bad.slice(4);
    setCodeInput(badFormatted);
    simApi.joinPlayer(badFormatted, pName, '');
  };

  return (
    <div className="space-y-6">
      <div className="codex-card p-5">
        <div className="flex flex-wrap items-center justify-between gap-3 mb-3">
          <div>
            <h2 className="font-display text-2xl text-[#f5e2bd]">LAN Create / Join Room — Proof of Concept Lab</h2>
            <p className="text-[#d7c09a] text-[15px] mt-1 max-w-4xl leading-relaxed">
              Two simulated endpoints below walk the exact <code className="font-code text-xs text-[#eccb7d]">networking/net_session.gd</code> and{' '}
              <code className="font-code text-xs text-[#eccb7d]">packet_policy.gd</code> state machine. This browser page is the review shell (not the game client); the downloadable Godot project runs real{' '}
              <code className="font-code text-xs text-[#eccb7d]">WebSocketMultiplayerPeer</code> sockets — verified below with a real two-process test.
            </p>
          </div>
          <span className="badge-pill">Transport: WebSocket (ws:// on LAN TCP) · Ports 7777–7784</span>
        </div>

        <div className="grid md:grid-cols-2 gap-4 mt-4 mb-4">
          <div className="codex-card-light p-3">
            <div className="text-[11px] uppercase tracking-wider text-[#caa45d] font-semibold mb-2">GM host-side platform (selected for Create Room)</div>
            <div className="flex gap-2">
              <button className={`flex-1 py-1.5 rounded text-xs font-semibold ${sim.gmPlatform === 'android' ? 'btn-gold-dark' : 'btn-outline-gold'}`} onClick={() => simApi.setGmPlatform('android')}>
                Android APK (can host)
              </button>
              <button className={`flex-1 py-1.5 rounded text-xs font-semibold ${sim.gmPlatform === 'html5' ? 'btn-gold-dark' : 'btn-outline-gold'}`} onClick={() => simApi.setGmPlatform('html5')}>
                HTML5 Browser (cannot host)
              </button>
            </div>
          </div>
          <div className="codex-card-light p-3">
            <div className="text-[11px] uppercase tracking-wider text-[#caa45d] font-semibold mb-2">Player client platform</div>
            <div className="flex gap-2">
              <button className={`flex-1 py-1.5 rounded text-xs font-semibold ${sim.playerPlatform === 'html5' ? 'btn-gold-dark' : 'btn-outline-gold'}`} onClick={() => simApi.setPlayerPlatform('html5')}>
                Phone/PC Browser (HTML5)
              </button>
              <button className={`flex-1 py-1.5 rounded text-xs font-semibold ${sim.playerPlatform === 'android' ? 'btn-gold-dark' : 'btn-outline-gold'}`} onClick={() => simApi.setPlayerPlatform('android')}>
                Android APK (also has native UDP nearby beacon)
              </button>
            </div>
          </div>
        </div>

        <div className="flex flex-wrap gap-2">
          <button className="btn-gold-dark px-3 py-2 rounded-md text-sm font-semibold" onClick={() => simApi.applyTx((s) => hostRoomTransition(s, { platform: 'android', ip: gmIp, roomName, gmName }))}>
            1 · Host on Android GM
          </button>
          <button
            className="btn-outline-gold px-3 py-2 rounded-md text-sm font-semibold"
            onClick={() =>
              simApi.applyTx((s) => {
                const afterHost = s.gmActive ? s : hostRoomTransition(s, { platform: 'android', ip: gmIp, roomName, gmName });
                const joined = joinPlayerTransition(afterHost, afterHost.roomCode, pName, '');
                return { ...joined, playerPlatform: sim.playerPlatform };
              })
            }
          >
            2 · Player joins with GM&apos;s real code ({sim.gmActive ? sim.roomCode : 'hosts first'})
          </button>
          <button className="btn-outline-gold px-3 py-2 rounded-md text-sm font-semibold" onClick={handleTypo}>
            Try 1 mistyped character (CRC-5)
          </button>
          <button
            className="btn-outline-gold px-3 py-2 rounded-md text-sm font-semibold"
            onClick={() => simApi.applyTx((s) => hostRoomTransition(s, { platform: 'html5' }))}
          >
            Try hosting from HTML5 browser
          </button>
          <button className="btn-outline-gold px-3 py-2 rounded-md text-sm font-semibold ml-auto" onClick={simApi.resetAll}>
            Reset Lab
          </button>
        </div>
      </div>

      <div className="grid lg:grid-cols-2 gap-6 items-start">
        {/* GM DEVICE */}
        <div className="max-w-[500px] w-full mx-auto">
          <div className="text-center text-xs uppercase tracking-[0.18em] text-[#d6b36a] mb-2 font-display">GM Device · Peer ID 1 (Authority)</div>
          <div className="device-bezel rounded-[28px] p-3">
            <div className="godot-screen rounded-[20px] p-4 min-h-[690px]" style={woodCss}>
              {!sim.gmActive ? (
                <div className="godot-panel p-5 space-y-3">
                  <h3 className="font-display font-bold text-2xl text-center" style={{ color: '#6b1f1a' }}>Create a Room (GM)</h3>
                  <div className="godot-inner p-2.5 text-[14px] font-semibold" style={{ color: sim.gmStatusErr ? '#9e1c16' : '#6b1f1a' }}>{sim.gmStatus}</div>

                  <label className="block text-[14px] font-semibold">GM display name</label>
                  <input className="godot-input w-full px-3 py-2 text-[16px]" value={gmName} maxLength={32} onChange={(e) => setGmName(e.target.value)} />

                  <label className="block text-[14px] font-semibold">Room name</label>
                  <input className="godot-input w-full px-3 py-2 text-[16px]" value={roomName} maxLength={48} onChange={(e) => setRoomName(e.target.value)} />

                  <label className="block text-[14px] font-semibold">Local network interface (GM Wi-Fi / hotspot IPv4)</label>
                  <select className="godot-input w-full px-3 py-2 text-[15px]" value={gmIp} onChange={(e) => setGmIp(e.target.value)}>
                    <option value="192.168.43.1">192.168.43.1 — Android Hotspot gateway</option>
                    <option value="192.168.1.50">192.168.1.50 — Home Wi-Fi router LAN</option>
                    <option value="10.0.0.5">10.0.0.5 — Private 10.x LAN</option>
                    <option value="172.20.10.1">172.20.10.1 — 172.20.x hotspot LAN</option>
                  </select>

                  <button
                    type="button"
                    className="godot-btn-primary w-full py-3 text-[17px] mt-2"
                    onClick={() => simApi.hostGm({ platform: sim.gmPlatform, ip: gmIp, roomName, gmName })}
                  >
                    Host Room on Port {DEFAULT_PORT}
                  </button>
                  {sim.gmPlatform === 'html5' && (
                    <p className="text-[13px] text-center" style={{ color: '#664a31' }}>Currently simulating HTML5 host (expected to refuse cleanly).</p>
                  )}
                </div>
              ) : (
                <div className="godot-panel p-5 space-y-3">
                  <p className="text-[13px] font-semibold text-center" style={{ color: '#6b1f1a' }}>{sim.gmStatus}</p>
                  <h3 className="font-display font-bold text-[26px] text-center" style={{ color: '#6b1f1a' }}>GM Lobby (Host)</h3>
                  <div className="godot-inner p-3 text-center">
                    <div className="text-[14px]" style={{ color: '#664a31' }}>{sim.gmRoomName}</div>
                    <div className="font-display font-bold text-[46px] leading-tight tracking-widest" style={{ color: '#6b1f1a' }}>{sim.roomCode}</div>
                    <div className="text-[13px] font-code mt-0.5" style={{ color: '#2b1b12' }}>ws://{sim.roomIp}:{sim.bindPort}</div>
                    <button
                      type="button"
                      className="godot-btn mt-2 px-4 py-1.5 text-[13px]"
                      onClick={() => {
                        try { navigator.clipboard?.writeText(sim.roomCode); } catch { /* ignore */ }
                        setCopied(true);
                        setTimeout(() => setCopied(false), 1400);
                      }}
                    >
                      {copied ? 'Copied!' : 'Copy Room Code'}
                    </button>
                  </div>

                  <div className="text-[15px] font-display font-bold" style={{ color: '#6b1f1a' }}>Seats view ({((sim.privateLobby?.seats as Dict[]) || []).length})</div>
                  <div className="space-y-1.5">
                    {((sim.privateLobby?.seats as Dict[]) || []).map((s, idx) => (
                      <div key={idx} className="godot-inner px-3 py-2 flex justify-between items-center text-[15px]">
                        <span><strong>{String(s.display_name)}</strong> · {s.is_gm ? 'GM' : 'Player'}</span>
                        <span style={{ color: '#6b1f1a' }}>{s.ready ? 'Ready' : 'Not ready'}</span>
                      </div>
                    ))}
                  </div>

                  <div className="godot-inner p-3 space-y-1 text-[12.5px] leading-snug">
                    <div className="font-display font-bold text-[14px]" style={{ color: '#6b1f1a' }}>GM-only on this device (never transmitted)</div>
                    <div><strong>dm_notes:</strong> {String(sim.privateLobby?.dm_notes)}</div>
                    <div><strong>preloaded_maps:</strong> {(((sim.privateLobby?.preloaded_maps as unknown[]) || []).length)} unrevealed maps held on GM</div>
                    <div><strong>hidden_creatures:</strong> 1 · <strong>hidden_loot:</strong> 1 · <strong>secret_rolls:</strong> 1</div>
                    <div style={{ color: '#664a31' }}>Even seat['private_character_sheet_note'] is stripped by the allowlist builder.</div>
                  </div>

                  <button type="button" className="godot-btn w-full py-2.5 text-[16px]" onClick={simApi.leaveGm}>Leave Room / Close Room</button>
                </div>
              )}
            </div>
          </div>
        </div>

        {/* PLAYER DEVICE */}
        <div className="max-w-[500px] w-full mx-auto">
          <div className="text-center text-xs uppercase tracking-[0.18em] text-[#d6b36a] mb-2 font-display">
            Player Device · {sim.playerPlatform === 'html5' ? 'HTML5 Browser Client' : 'Android APK Client'}
          </div>
          <div className="device-bezel rounded-[28px] p-3">
            <div className="godot-screen rounded-[20px] p-4 min-h-[690px]" style={woodCss}>
              {!sim.playerConnected || !sim.playerView ? (
                <div className="godot-panel p-5 space-y-3">
                  <p className="text-[13.5px] font-semibold text-center leading-snug" style={{ color: sim.playerStatusErr ? '#9e1c16' : '#6b1f1a' }}>{sim.playerStatus}</p>
                  <h3 className="font-display font-bold text-[25px] text-center" style={{ color: '#6b1f1a' }}>Join a Room (by code)</h3>
                  <p className="text-[13.5px] leading-snug" style={{ color: '#664a31' }}>
                    Type the GM&apos;s code (letters or numbers — auto-formats <code className="font-code text-xs">XXXX-XXXX</code>). CRC-5 checks typos on your device before sending a single packet.
                  </p>
                  <label className="block text-[14px] font-semibold">Your name at the table</label>
                  <input className="godot-input w-full px-3 py-2 text-[17px]" value={pName} maxLength={32} onChange={(e) => setPName(e.target.value)} />

                  <label className="block text-[14px] font-semibold">Room code</label>
                  <input
                    className="godot-input w-full px-3 py-2 text-center font-display font-bold text-[28px] tracking-widest"
                    value={codeInput}
                    maxLength={9}
                    placeholder="XXXX-XXXX"
                    onChange={(e) => setCodeInput(formatInput(e.target.value))}
                  />
                  {sim.gmActive && (
                    <div className="text-center text-[12.5px]" style={{ color: '#664a31' }}>
                      (Host is showing <button type="button" className="underline font-bold" style={{ color: '#6b1f1a' }} onClick={() => { setCodeInput(sim.roomCode); setManualInput(''); }}>{sim.roomCode}</button> — click to autofill for convenience)
                    </div>
                  )}

                  <label className="block text-[13px] leading-snug" style={{ color: '#664a31' }}>Manual IP:port fallback (optional — for 127.0.0.1 same-PC tests or custom ports)</label>
                  <input className="godot-input w-full px-3 py-2 text-[15px]" value={manualInput} placeholder="192.168.43.1:7777" onChange={(e) => setManualInput(e.target.value)} />

                  {sim.playerPlatform === 'android' && sim.gmActive && (
                    <div className="godot-inner p-2.5 text-[13px]">
                      Nearby rooms (native UDP beacon port 7788): <strong>{sim.gmRoomName}</strong> —{' '}
                      <button type="button" className="underline font-bold" style={{ color: '#6b1f1a' }} onClick={() => { setCodeInput(sim.roomCode); setManualInput(''); }}>
                        use {sim.roomCode}
                      </button>
                    </div>
                  )}

                  <button type="button" className="godot-btn-primary w-full py-3 text-[17px] mt-1" onClick={() => simApi.joinPlayer(codeInput, pName, manualInput)}>
                    Join Room on LAN
                  </button>
                  {sim.playerPlatform === 'html5' && (
                    <p className="text-[12.5px] leading-snug" style={{ color: '#664a31' }}>
                      In real HTML5 export this calls <code className="font-code text-xs">WebSocketMultiplayerPeer.create_client("ws://ip:7777")</code>. Serve page via{' '}
                      <code className="font-code text-xs">http://</code> on LAN (not https://) so ws:// is not blocked.
                    </p>
                  )}
                </div>
              ) : (
                <div className="godot-panel p-5 space-y-3">
                  <p className="text-[13px] font-semibold text-center" style={{ color: '#6b1f1a' }}>{sim.playerStatus}</p>
                  <h3 className="font-display font-bold text-[26px] text-center" style={{ color: '#6b1f1a' }}>Player Seat</h3>
                  <div className="space-y-1.5">
                    {((sim.playerView.seats as Dict[]) || []).map((s, i) => (
                      <div key={i} className="godot-inner px-3 py-2 flex justify-between items-center text-[15px]">
                        <span><strong>{String(s.display_name)}</strong> · {s.is_gm ? 'GM' : 'Player'}</span>
                        <span style={{ color: '#6b1f1a' }}>{s.ready ? 'Ready' : 'Not ready'}</span>
                      </div>
                    ))}
                  </div>
                  <button type="button" className="godot-btn w-full py-2.5 text-[16px]" onClick={simApi.toggleReady}>
                    {(() => {
                      const mine = ((sim.playerView.seats as Dict[]) || []).find((x) => String(x.seat_id) === sim.playerSeatId);
                      return mine?.ready ? 'Mark Not Ready' : 'Mark Ready';
                    })()}
                  </button>

                  <div className="godot-inner p-3">
                    <div className="flex items-center justify-between gap-2 flex-wrap">
                      <div className="font-display font-bold text-[14px]" style={{ color: '#6b1f1a' }}>Exact JSON on player device (player_view)</div>
                      <span className="text-[11px] font-semibold px-2 py-0.5 rounded bg-black/15" style={{ color: '#4a341b' }}>
                        {findForbiddenKeys(sim.playerView).length === 0 ? 'Forbidden keys: 0' : 'LEAK DETECTED'}
                      </span>
                    </div>
                    <pre className="font-code text-[10.5px] leading-[1.35] mt-2 overflow-auto max-h-[185px] p-2 rounded" style={{ background: 'rgba(55,30,12,0.12)', color: '#2b1b12' }}>
                      {JSON.stringify(sim.playerView, null, 2)}
                    </pre>
                  </div>

                  <button
                    type="button"
                    className="godot-btn w-full py-2.5 text-[16px]"
                    onClick={() => simApi.leavePlayerOnly()}
                  >
                    Leave Room
                  </button>
                </div>
              )}
            </div>
          </div>
        </div>
      </div>

      {/* Audit + live test proof */}
      <div className="grid lg:grid-cols-2 gap-6">
        <div className="codex-card p-5">
          <h3 className="font-display text-lg text-[#f1d59c] mb-2">Live Firewall &amp; Handshake Audit Log</h3>
          <div className="codex-card-light p-3 font-code text-[12px] leading-relaxed space-y-1 max-h-60 overflow-auto">
            {sim.audit.length === 0 ? (
              <div className="text-[#c7ae84]">Press “1 · Host on Android GM”, then “2 · Player joins with GM&apos;s real code” above to see packets and allowlist filtering.</div>
            ) : sim.audit.map((a, i) => <div key={i} className="text-[#f0d9ad]">› {a}</div>)}
          </div>
        </div>
        <div className="codex-card p-5">
          <div className="flex flex-wrap items-center justify-between gap-2 mb-2">
            <h3 className="font-display text-lg text-[#f1d59c]">Actual Godot 4.4.1 Live Socket Test Result</h3>
            <span className="badge-pill" style={{ color: '#a8e6b0' }}>Passed · real WebSockets</span>
          </div>
          <pre className="codex-card-light p-3 font-code text-[12px] leading-relaxed overflow-x-auto text-[#c9ebc8]">{LIVE_TEST_LOG}</pre>
          <p className="text-[13.5px] text-[#d6bf98] mt-2 leading-relaxed">
            Reproduce from unzipped <code className="font-code text-xs">godot/</code>:{' '}
            <code className="font-code text-xs text-[#f1d59c]">GODOT=godot4 bash tools/run_live_lan_test.sh</code> (uses loopback in one box, LAN IPv4 across devices).
          </p>
        </div>
      </div>

      {/* Protocol v2 lab: intents, hidden rolls, pause, chronicle */}
      <div className="codex-card p-5 space-y-4">
        <div className="flex flex-wrap items-center justify-between gap-2">
          <h3 className="font-display text-xl text-[#f4dcaa]">Protocol v2 Live Controls (envelope pipeline)</h3>
          <span className="badge-pill">GM seq counter: {sim.seq}</span>
        </div>
        <div className="flex flex-wrap gap-2">
          <button className="btn-gold-dark px-3 py-2 rounded-md text-xs font-semibold" onClick={simApi.gmHiddenRoll}>GM: Hidden Perception Roll (players see only “DM rolled”)</button>
          <button className="btn-outline-gold px-3 py-2 rounded-md text-xs font-semibold" onClick={simApi.gmPublicRoll}>GM: Public d20 Roll</button>
          <button className="btn-outline-gold px-3 py-2 rounded-md text-xs font-semibold" onClick={simApi.togglePause}>GM: {sim.privateLobby && (sim.privateLobby.rules as { paused?: boolean }).paused ? 'Resume Room' : 'Pause Room (lock intents)'}</button>
          <button className="btn-outline-gold px-3 py-2 rounded-md text-xs font-semibold" onClick={simApi.playerRoll} disabled={!sim.playerConnected}>Player: Roll d20 (INTENT_ROLL on GM)</button>
          <button className="btn-outline-gold px-3 py-2 rounded-md text-xs font-semibold" onClick={() => simApi.playerTalk('Ready when you are!')} disabled={!sim.playerConnected}>Player: Send TABLE_TALK</button>
        </div>
        <div className="grid lg:grid-cols-2 gap-4">
          <div className="codex-card-light p-3.5 space-y-2">
            <div className="font-display text-sm text-[#f2d69b]">GM Chronicle (full — audience tags visible)</div>
            <div className="space-y-1 max-h-44 overflow-auto">
              {sim.privateLobby && Array.isArray((sim.privateLobby as { chronicle_entries?: unknown[] }).chronicle_entries) ? (
                ((sim.privateLobby as unknown as { chronicle_entries: Array<{ id: string; channel: string; audience: string; payload: { text?: string; expr?: string; total?: number; author?: string } }> }).chronicle_entries).map((c) => (
                  <div key={c.id} className={`text-[12px] leading-snug rounded px-2 py-1 ${c.audience === 'gm_only' ? 'bg-[#4a1410]/70 text-[#ffcfae]' : 'bg-black/30 text-[#ecdbb6]'}`}>
                    <span className="font-code text-[10px] mr-1.5 opacity-70">[{c.channel}·{c.audience}]</span>
                    {c.payload.expr ? `${c.payload.author ?? 'GM'} rolled ${c.payload.expr} = ${c.payload.total}` : (c.payload.text ?? '')}
                  </div>
                ))
              ) : <div className="text-xs text-[#c9ad80]">Host a room to begin the chronicle.</div>}
            </div>
          </div>
          <div className="codex-card-light p-3.5 space-y-2">
            <div className="font-display text-sm text-[#f2d69b]">Player Device (audience “all” only + roll toasts)</div>
            <div className="space-y-1 max-h-44 overflow-auto">
              {sim.playerView && Array.isArray((sim.playerView as { chronicle_public?: unknown[] }).chronicle_public) ? (
                ((sim.playerView as unknown as { chronicle_public: Array<{ id: string; channel: string; payload: { text?: string; expr?: string; total?: number; author?: string } }> }).chronicle_public).map((c) => (
                  <div key={c.id} className="text-[12px] leading-snug rounded px-2 py-1 bg-black/30 text-[#ecdbb6]">
                    <span className="font-code text-[10px] mr-1.5 opacity-70">[{c.channel}]</span>
                    {c.payload.expr ? `${c.payload.author ?? ''} rolled ${c.payload.expr} = ${c.payload.total}` : (c.payload.text ?? '')}
                  </div>
                ))
              ) : <div className="text-xs text-[#c9ad80]">Join a room to receive CHRONICLE_APPEND (audience “all” only).</div>}
              {sim.playerToasts.map((t, i) => (
                <div key={i} className="text-[11px] font-code rounded px-2 py-1 bg-[#2a180c] text-[#f5c96e] border border-[#c89d45]/25">{t}</div>
              ))}
            </div>
          </div>
        </div>
        <p className="text-[12px] text-[#cdb28a] leading-relaxed">
          Every control above walks the exact <code className="font-code text-[11px]">net_session.gd</code> envelope pipeline: intents validated server-side (paused rooms reject mutations — try Pause then Player roll), rolls executed on GM RNG, hidden rolls broadcast as <code className="font-code text-[11px]">ROLL_TOAST{'{'}kind:“gm_hidden”, total:null{'}'}</code>, chronicle entries filtered by <code className="font-code text-[11px]">audience</code>.
        </p>
      </div>

      <div className="codex-card p-5 flex flex-col sm:flex-row items-center sm:items-start gap-5">
        <a href="assets/previews/godot_host_lobby_screenshot.png" target="_blank" rel="noreferrer" className="shrink-0 block w-44 rounded-lg overflow-hidden border border-[#c89d45]/50 shadow-lg">
          <img src="assets/previews/godot_host_lobby_screenshot.png" alt="Actual Godot rendered GM Lobby" className="w-full h-auto block" />
        </a>
        <div className="space-y-2 text-[13.5px] text-[#e4d0aa] leading-relaxed">
          <h3 className="font-display text-lg text-[#f5dca4]">Actual Godot Engine Render — Room Lobby (GM Host)</h3>
          <p>
            This image was rendered by the <strong>real Godot 4.4.1.stable binary</strong> running <code className="font-code text-xs text-[#f0cf86]">scenes/room/room.tscn</code> in its own host_room() flow (OpenGL 4.5 Compatibility) — click to open the full 720×1280 PNG.
          </p>
          <p className="text-[#cdb387]">
            The loopback code <code className="font-code text-xs">FW00-0082</code> shown in this Linux sandbox encodes <code className="font-code text-xs">127.0.0.1</code> because the container only exposed loopback IPv4. On a phone Wi-Fi/hotspot, <code className="font-code text-xs">IP.get_local_addresses()</code> returns the real LAN IP (e.g. <code className="font-code text-xs">192.168.43.1</code> → <code className="font-code text-xs">R2M2-P088</code>). Notice the DM note, 3 preloaded unused maps, hidden creature/loot counts and secret rolls shown on GM are absent from the player view keys.
          </p>
        </div>
      </div>
    </div>
  );
}
