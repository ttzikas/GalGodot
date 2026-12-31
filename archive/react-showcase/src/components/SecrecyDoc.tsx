import { useMemo, useState } from 'react';
import { ShieldCheck, Lock, Download, BookOpen, Copy, Check, ArrowRight, X } from 'lucide-react';
import { ALL_SCHEMAS, DESIGN_DOC_MD } from '../data/sources';
import { encode, decode } from '../lib/roomCode';
import { FORBIDDEN_PLAYER_KEYS } from '../lib/policy';
import { downloadTextBlob } from '../lib/bundles';
import { downloadSourceFile } from '../lib/downloadGodot';

function countOccurrences(obj: unknown, keyName: string, acc: string[] = []): string[] {
  if (Array.isArray(obj)) {
    obj.forEach((v) => countOccurrences(v, keyName, acc));
  } else if (obj !== null && typeof obj === 'object') {
    for (const [k, v] of Object.entries(obj)) {
      if (k === keyName) acc.push(String(v));
      countOccurrences(v, keyName, acc);
    }
  }
  return acc;
}

const PLATFORM_ROWS = [
  ['Android APK (native)', 'Yes — create_server(port, "*")', 'Yes — WebSocket client', 'Full (can host hotspot/Wi-Fi rooms)'],
  ['Desktop native build', 'Yes — create_server(port, "*")', 'Yes — WebSocket client', 'Full'],
  ['HTML5 phone / PC browser', 'Blocked by browser sandbox → clean parchment error', 'Yes — ws:// via create_client', 'Joins Android/native hosts on LAN by 8-char code'],
];

const EXPORT_MATRIX = [
  { kind: 'local_profile', who: 'Any device (live in Phase 1)', contents: 'Display names, volume/mute, non-secret recent_rooms', share: 'Personal (no GM secrets)', ok: true },
  { kind: 'player_character_pack', who: 'Player (own sheets) / GM', contents: 'character.schema.json records only (Phase 2+)', share: 'Safe (character sheets, not maps)', ok: true },
  { kind: 'character_library', who: 'Any device owning sheets', contents: 'Characters + template sheets (Phase 2+)', share: 'Safe (no room state)', ok: true },
  { kind: 'session_chronicle', who: 'GM sharing a session retelling', contents: 'summaryPublicView + chronicleEntryPublic ONLY (no gm_private_notes, no target_value)', share: 'Safe when built via public $defs', ok: true },
  { kind: 'room_backup_gm', who: 'GM local (Phase 1 local lobby backup)', contents: 'GM room state snapshot (PoC includes dm_notes, preloaded_maps fixtures)', share: 'NEVER to players', ok: false },
  { kind: 'gm_adventure', who: 'GM full backup (Phase 2+)', contents: 'Full room_private: preloaded maps, seeds, hidden creatures/loot, dm_notes, secret chronicle, transcripts', share: 'NEVER — GM ONLY', ok: false },
];

const SECRECY_ROWS = [
  ['Hidden creatures / NPCs / traps', 'hidden == true OR outside visible_cells', 'Omitted ENTIRELY from miniatures/objects. Player never receives {hidden:true} markers, positions of unseen monsters, or spoiler gm_label (only public_label).'],
  ['Hidden loot & unidentified magic', 'loot_stash (loot_visible_to_players=false), loot_tables', 'Never synced. Public loot on ground only has {label, qty, icon_png} — stat_modifiers/magic bonuses/curses only appear on my_character after identification.'],
  ['DM notes', 'dm_notes (map & room), dm_hook_notes, title (GM title vs public_title), npc.personality_note, gm_private_notes in summaries', 'Never referenced by allowlist builder. Summary sharing uses summaryPublicView ($ref-safe). GM internal title separated from public_title.'],
  ['Secret "DM rolled" dice', 'chronicle entries with visibility="gm_only", RNG on server (RandomNumberGenerator on host)', 'Zero roll packet sent on secret roll. Reveal creates a NEW public entry with diceResultPublic (expression_public, outcome_label like "Hit"/"Miss") — target AC/DC (target_value) omitted!'],
  ['Preloaded unused maps (3–4+)', 'maps + preloaded_map_ids on GM only', 'Never synced — not names, not count, not thumbnails, not map_ids. Live switch sends ONE active map with fresh random map_instance_token.'],
  ['Procedural map seed', 'generator.procedural_seed, loop_chance, room params', 'NEVER sent (seed would let client regenerate whole dungeon). Players get only explicit terrain_cells DTOs for explored ∪ visible cells — not even map width/height bounds.'],
  ['Other players\' private sheet notes', 'character.notes, story_hooks (owner_and_gm_only)', 'my_character populated ONLY with recipient\'s own sheet and sent via rpc_id(owner_peer_id) — never .rpc() fan-out to all players.'],
];

export default function SecrecyDoc() {
  const [ip, setIp] = useState('192.168.43.1');
  const [tryCode, setTryCode] = useState('R2M2-P088');
  const [viewing, setViewing] = useState<{ title: string; content: string } | null>(null);
  const [showDoc, setShowDoc] = useState(false);
  const [copied, setCopied] = useState(false);

  const liveCode = useMemo(() => encode(ip, 7777), [ip]);
  const decodedLive = useMemo(() => decode(liveCode), [liveCode]);
  const testDecoded = useMemo(() => decode(tryCode), [tryCode]);

  const schemaInfo = useMemo(() => {
    return ALL_SCHEMAS.map((s) => {
      const parsed = JSON.parse(s.content) as Record<string, unknown>;
      const secVals = countOccurrences(parsed, 'x-secrecy');
      const req = Array.isArray(parsed.required) ? parsed.required.length : 0;
      const defs = parsed.$defs && typeof parsed.$defs === 'object' ? Object.keys(parsed.$defs as Record<string, unknown>) : [];
      return {
        name: s.name,
        raw: s.content,
        title: String(parsed.title || s.name).split(' — ')[0],
        desc: String(parsed.description || '').slice(0, 260),
        closed: parsed.additionalProperties === false,
        hasSecKeywordOnlyInDefs: s.name === 'net_message.schema.json' || s.name === 'export_bundle.schema.json',
        req,
        defs,
        secCount: secVals.length,
        secSamples: Array.from(new Set(secVals)).slice(0, 3),
      };
    });
  }, []);

  const copy = async (txt: string) => {
    try { await navigator.clipboard.writeText(txt); } catch { /* ignore */ }
    setCopied(true);
    setTimeout(() => setCopied(false), 1400);
  };

  return (
    <div className="space-y-6">
      <div className="codex-card p-5 space-y-3">
        <div className="flex flex-wrap items-start justify-between gap-4">
          <div>
            <h2 className="font-display text-2xl text-[#f5e2bd]">Networking &amp; Data-Schema Design — Strict Secrecy &amp; Offline JSON</h2>
            <p className="text-[15px] text-[#d8c19b] leading-relaxed mt-1 max-w-3xl">
              Complete written architecture is in <code className="font-code text-xs text-[#eccb7d]">docs/NETWORKING_AND_DATA_SCHEMA.md</code> inside the zip (and downloadable below). All 8 JSON Schemas are valid{' '}
              <strong>Draft 2020-12</strong> and cross-validated offline with sample fixtures.
            </p>
          </div>
          <div className="flex flex-wrap gap-2">
            <button className="btn-gold-dark px-3.5 py-2 rounded-md text-xs font-semibold flex items-center gap-2" onClick={() => downloadTextBlob('NETWORKING_AND_DATA_SCHEMA.md', DESIGN_DOC_MD, 'text/markdown;charset=utf-8')}>
              <Download size={14} /> Download design doc
            </button>
            <button className="btn-outline-gold px-3.5 py-2 rounded-md text-xs font-semibold flex items-center gap-2" onClick={() => setShowDoc(true)}>
              <BookOpen size={14} /> Read full doc inline
            </button>
          </div>
        </div>

        {/* Transport table */}
        <div className="overflow-x-auto pt-2">
          <table className="w-full text-left text-[13px] border-collapse">
            <thead>
              <tr className="text-[#e9c879] font-display text-[11px] border-b border-[#c89d45]/35">
                <th className="py-2 pr-3">Target Platform</th>
                <th className="py-2 pr-3">Create a Room (Host)</th>
                <th className="py-2 pr-3">Join a Room (by code)</th>
                <th className="py-2">Design Decision</th>
              </tr>
            </thead>
            <tbody className="text-[#ecd8b4]">
              {PLATFORM_ROWS.map((r, i) => (
                <tr key={i} className="border-b border-white/5">
                  <td className="py-2.5 pr-3 font-semibold text-[#f4dca9]">{r[0]}</td>
                  <td className="py-2.5 pr-3">{r[1]}</td>
                  <td className="py-2.5 pr-3">{r[2]}</td>
                  <td className="py-2.5 text-[#cdb388]">{r[3]}</td>
                </tr>
              ))}
            </tbody>
          </table>
        </div>
        <div className="codex-card-light p-3 text-[12.5px] text-[#e4cfa7] leading-relaxed">
          <strong>Why <code className="font-code">WebSocketMultiplayerPeer</code> over LAN and not ENet UDP?</strong> Browsers (Godot HTML5 export) have no UDP sockets (no ENet, no UDP discovery broadcast, no listening sockets). WebSocket works on Android native and HTML5 clients from one codebase. Serve browser client over <strong>plain <code className="font-code">http://</code> on LAN</strong> (not <code className="font-code">https://</code>, which blocks <code className="font-code">ws://</code> mixed content), with <code className="font-code">thread_support=false</code> so plain Python http.server works without COOP/COEP headers. The local static HTTP server serves client program files only — zero game state flows through it.
        </div>
      </div>

      {/* Live Room Code Codec */}
      <div className="codex-card p-5 grid lg:grid-cols-2 gap-6">
        <div className="space-y-3">
          <h3 className="font-display text-lg text-[#f3d899]">Room Code Format (live encoder running room_code.gd logic)</h3>
          <p className="text-[13.5px] text-[#d4bd96] leading-relaxed">
            40 bits → 8 Crockford Base32 chars (alphabet excludes I, L, O, U): <strong>32 bits IPv4</strong> + <strong>3 bits port slot</strong> (ports 7777–7784) + <strong>5-bit CRC-5</strong> (poly 0x15, init 0x1F). Detects 100% of single mistyped characters (verified 0/248 missed). Because IPv4 is inside the code, browser clients join by code with zero UDP discovery!
          </p>
          <label className="block text-xs text-[#e6cb95] font-semibold">GM IPv4 on local Wi-Fi / hotspot</label>
          <input className="w-full px-3 py-2 rounded bg-black/45 border border-[#c89d45]/40 font-code text-sm text-[#f7e3bc] outline-none" value={ip} onChange={(e) => setIp(e.target.value)} />
          <div className="flex flex-wrap gap-1.5">
            {['192.168.43.1', '192.168.1.50', '10.0.0.5', '172.20.10.1', '127.0.0.1'].map((preset) => (
              <button key={preset} className="btn-outline-gold px-2.5 py-1 rounded text-xs font-code" onClick={() => setIp(preset)}>{preset}</button>
            ))}
          </div>
          <div className="godot-inner p-3 text-center rounded">
            <div className="text-[11px] font-body text-[#5b3d22]">Shareable 8-character room code</div>
            <div className="font-display font-bold text-4xl tracking-widest" style={{ color: '#6b1f1a' }}>{liveCode || 'INVALID IP'}</div>
            <div className="font-code text-[11px] text-[#2b1b12] mt-1">
              Decodes back to {decodedLive.ip || '—'}:{decodedLive.port} {decodedLive.ok ? '(checksum OK)' : ''}
            </div>
          </div>
        </div>

        <div className="space-y-3 lg:border-l lg:border-[#c89d45]/25 lg:pl-6">
          <h3 className="font-display text-lg text-[#f3d899]">Try Decoding a Code (CRC check)</h3>
          <input className="w-full px-3 py-2 rounded bg-black/45 border border-[#c89d45]/40 font-code text-lg tracking-widest text-[#f7e3bc] outline-none" value={tryCode} maxLength={9} onChange={(e) => setTryCode(e.target.value)} />
          <div className={`p-3 rounded text-sm font-code ${testDecoded.ok ? 'bg-emerald-950/50 text-emerald-300 border border-emerald-600/30' : 'bg-red-950/50 text-red-200 border border-red-500/35'}`}>
            {testDecoded.ok ? `VALID → ws://${testDecoded.ip}:${testDecoded.port}` : testDecoded.error}
          </div>
          <div className="text-xs text-[#cdb28a] leading-relaxed space-y-1">
            <div className="font-semibold text-[#f1d291]">Threat model honesty (written in doc Section 5):</div>
            <p>Protocol-level secrecy means hidden monsters, dm_notes, preloaded maps &amp; seeds are <strong>never transmitted to player sockets</strong> — so a player inspecting memory, <code className="font-code text-xs">player_view</code> or local JSON finds nothing.</p>
            <p>Plain <code className="font-code">ws://</code> is not encrypted radio traffic; for private character notes on open Wi-Fi use WPA2/WPA3 or GM hotspot password (optional wss:// pinning notes included in doc).</p>
          </div>
        </div>
      </div>

      {/* Secrecy pipeline */}
      <div className="codex-card p-5 space-y-4">
        <div className="flex items-center gap-2">
          <ShieldCheck size={20} className="text-[#9fe3a8]" />
          <h3 className="font-display text-xl text-[#f4dcaa]">Strict GM-vs-Player Projection Pipeline</h3>
        </div>
        <div className="flex flex-col md:flex-row items-stretch md:items-center gap-3">
          <div className="codex-card-light p-3 flex-1">
            <div className="font-display text-xs text-[#ffba9e] mb-1 flex items-center gap-1.5"><Lock size={12} /> GM ONLY (RAM + GM user://)</div>
            <div className="text-xs text-[#e8d2ac]">room_private / private_lobby: dm_notes, preloaded_maps, hidden_creatures, hidden_loot, gm_only chronicle, generator seed.</div>
          </div>
          <div className="self-center text-[#e2c277]"><ArrowRight size={22} /></div>
          <div className="codex-card-light p-3 flex-1" style={{ borderColor: 'rgba(159,227,168,0.5)' }}>
            <div className="font-display text-xs text-[#9fe3a8] mb-1">1. Allowlist Build → 2. Firewall</div>
            <div className="text-xs text-[#e8d2ac]">project_*() constructs new Dictionary from named fields only. find_forbidden_keys() recursively rejects forbidden keys at ANY depth.</div>
          </div>
          <div className="self-center text-[#e2c277]"><ArrowRight size={22} /></div>
          <div className="codex-card-light p-3 flex-1">
            <div className="font-display text-xs text-[#f1cf83] mb-1">rpc_id(targetPeerId, _s2c_...)</div>
            <div className="text-xs text-[#e8d2ac]">Unverified sockets quarantined 10s (0 state packets). Personalized fields like my_seat_id &amp; my_character per recipient.</div>
          </div>
        </div>
        <div className="text-[11px] font-code text-[#cdb083] break-words leading-relaxed">
          FORBIDDEN_PLAYER_KEYS ({FORBIDDEN_PLAYER_KEYS.length}): {FORBIDDEN_PLAYER_KEYS.join(', ')}
        </div>
        <div className="overflow-x-auto">
          <table className="w-full text-left text-[12.5px] border-collapse">
            <thead>
              <tr className="text-[#e9c879] font-display text-[11px] border-b border-[#c89d45]/35">
                <th className="py-2 pr-3">Never Sync Category</th>
                <th className="py-2 pr-3">GM Authoritative Source</th>
                <th className="py-2">What Player Projection Does Instead</th>
              </tr>
            </thead>
            <tbody className="text-[#ead5b0]">
              {SECRECY_ROWS.map((r, i) => (
                <tr key={i} className="border-b border-white/5 align-top">
                  <td className="py-2.5 pr-3 font-semibold text-[#f5d89c] whitespace-nowrap">{r[0]}</td>
                  <td className="py-2.5 pr-3 text-[#cdb286]">{r[1]}</td>
                  <td className="py-2.5 text-[#f0dfc1]">{r[2]}</td>
                </tr>
              ))}
            </tbody>
          </table>
        </div>
        <div className="text-[12.5px] text-[#d8be8f] leading-relaxed codex-card-light p-3">
          <strong>Why not MultiplayerSynchronizer / MultiplayerSpawner?</strong> Those replicate properties to peers automatically. All game DTOs go through explicit allowlisted RPC methods on autoload <code className="font-code">/root/NetSession</code> (same NodePath &amp; script on all peers so Godot RPC signature checksums match on Android and HTML5). Pause mode is enforced server-side in <code className="font-code">_c2s_player_intent</code> too, not only by disabling buttons. Export paths in schemas are regex-restricted to <code className="font-code">^res://assets/images/.*\.png$</code> and <code className="font-code">^res://assets/audio/.*\.(ogg|wav)$</code>.
        </div>
      </div>

      {/* Export matrix */}
      <div className="codex-card p-5 space-y-3">
        <h3 className="font-display text-xl text-[#f4dcaa]">Offline JSON Export / Import — Privacy Matrix</h3>
        <p className="text-[13.5px] text-[#d3bc94]"><code className="font-code text-xs">SaveStore</code> writes atomically (<code className="font-code text-xs">.tmp → .bak → rename</code>) and wraps payloads in SHA-256 envelopes. Import refuses newer schema versions, checksum mismatches, &gt;25 MB files, and (on player side) any GM bundle kinds.</p>
        <div className="overflow-x-auto">
          <table className="w-full text-left text-[12.5px] border-collapse">
            <thead>
              <tr className="text-[#e9c879] font-display text-[11px] border-b border-[#c89d45]/35">
                <th className="py-2 pr-3">kind</th>
                <th className="py-2 pr-3">Exported by</th>
                <th className="py-2 pr-3">Payload contents</th>
                <th className="py-2">Player-share safe?</th>
              </tr>
            </thead>
            <tbody className="text-[#ecd8b4]">
              {EXPORT_MATRIX.map((r) => (
                <tr key={r.kind} className="border-b border-white/5 align-top">
                  <td className="py-2.5 pr-3 font-code text-[11.5px] text-[#f5d38c]">{r.kind}</td>
                  <td className="py-2.5 pr-3 text-[#ccb084]">{r.who}</td>
                  <td className="py-2.5 pr-3">{r.contents}</td>
                  <td className={`py-2.5 font-semibold ${r.ok ? 'text-emerald-300' : 'text-red-300'}`}>{r.share}</td>
                </tr>
              ))}
            </tbody>
          </table>
        </div>
        <p className="text-[12px] text-[#bfa375]">Cross-verified: Python canonical JSON SHA-256 == Godot <code className="font-code">canonical_json()</code> SHA-256 (including non-ASCII strings like “Zoë”), and a Godot-generated bundle validated against export_bundle.schema.json.</p>
      </div>

      {/* Schemas */}
      <div className="codex-card p-5 space-y-4">
        <div className="flex flex-wrap items-center justify-between gap-2">
          <div>
            <h3 className="font-display text-xl text-[#f4dcaa]">8 JSON Schema Files (Draft 2020-12)</h3>
            <p className="text-[13.5px] text-[#d3bc94]"><code className="font-code text-xs">player_projection.schema.json</code> uses <code className="font-code text-xs">additionalProperties: false</code> on every object — unknown/secret fields are rejected by validation.</p>
          </div>
          <span className="badge-pill" style={{ color: '#a5ebb0' }}>8/8 check_schema + samples OK</span>
        </div>
        <div className="grid md:grid-cols-2 gap-4">
          {schemaInfo.map((s) => (
            <div key={s.name} className="codex-card-light p-4 flex flex-col gap-2">
              <div className="flex flex-wrap items-center justify-between gap-2">
                <span className="font-code text-xs font-semibold text-[#f4d38d]">{s.name}</span>
                {s.closed ? <span className="text-[10px] px-2 py-0.5 rounded bg-emerald-950/70 text-emerald-300 border border-emerald-600/30">additionalProperties: false</span> : <span className="text-[10px] px-2 py-0.5 rounded bg-[#3b2818] text-[#f0ce85]">schema definition</span>}
              </div>
              <div className="text-sm font-semibold text-[#f0dfc0]">{s.title}</div>
              <p className="text-[11.5px] text-[#cbb087] leading-snug">{s.desc}…</p>
              <div className="text-[11px] text-[#e6cda1] flex flex-wrap gap-x-4 gap-y-1 pt-1">
                <span>Required keys: <strong>{s.req || 'via $ref'}</strong></span>
                {s.secCount > 0 ? <span>x-secrecy annotations: <strong className="text-[#ffbe8f]">{s.secCount}</strong></span> : <span>x-secrecy: 0 (packet or envelope schema)</span>}
              </div>
              {s.defs.length > 0 && (
                <div className="text-[10.5px] font-code text-[#bfdbbf] break-words">$defs: {s.defs.join(', ')}</div>
              )}
              <div className="flex gap-2 pt-2 mt-auto">
                <button className="btn-gold-dark flex-1 py-1.5 rounded text-xs font-semibold" onClick={() => setViewing({ title: s.name, content: s.raw })}>View JSON</button>
                <button className="btn-outline-gold px-3 py-1.5 rounded text-xs font-semibold" onClick={() => downloadSourceFile(`schemas/${s.name}`, s.raw)}>Download</button>
              </div>
            </div>
          ))}
        </div>
      </div>

      {/* Modal for JSON / Full doc */}
      {(viewing || showDoc) && (
        <div className="fixed inset-0 z-[100] bg-black/85 backdrop-blur-sm flex items-center justify-center p-3 sm:p-6">
          <div className="codex-card w-full max-w-5xl h-[88vh] flex flex-col overflow-hidden">
            <div className="p-3.5 flex flex-wrap items-center justify-between gap-2 border-b border-[#c89d45]/30">
              <div className="font-code text-sm text-[#f3d48d]">{showDoc ? 'docs/NETWORKING_AND_DATA_SCHEMA.md' : viewing?.title}</div>
              <div className="flex gap-2">
                <button
                  className="btn-outline-gold px-3 py-1.5 rounded text-xs flex items-center gap-1.5"
                  onClick={() => copy(showDoc ? DESIGN_DOC_MD : (viewing?.content || ''))}
                >
                  {copied ? <Check size={13} /> : <Copy size={13} />} {copied ? 'Copied' : 'Copy all'}
                </button>
                <button
                  className="btn-gold-dark px-3 py-1.5 rounded text-xs flex items-center gap-1.5"
                  onClick={() => {
                    if (showDoc) downloadTextBlob('NETWORKING_AND_DATA_SCHEMA.md', DESIGN_DOC_MD, 'text/markdown;charset=utf-8');
                    else if (viewing) downloadTextBlob(viewing.title, viewing.content, 'application/json');
                  }}
                >
                  <Download size={13} /> Download
                </button>
                <button className="btn-outline-gold px-2.5 py-1.5 rounded text-xs flex items-center gap-1" onClick={() => { setViewing(null); setShowDoc(false); }}>
                  <X size={14} /> Close
                </button>
              </div>
            </div>
            {showDoc ? (
              <div className="flex-1 overflow-auto p-5 sm:p-7 font-body text-[15.5px] leading-relaxed text-[#efe1c5] whitespace-pre-wrap" style={{ background: '#1a100a' }}>
                {DESIGN_DOC_MD}
              </div>
            ) : (
              <pre className="flex-1 overflow-auto p-4 font-code text-xs leading-relaxed text-[#f2e1c3] whitespace-pre" style={{ background: '#120b07' }}>
                {viewing?.content}
              </pre>
            )}
          </div>
        </div>
      )}
    </div>
  );
}
