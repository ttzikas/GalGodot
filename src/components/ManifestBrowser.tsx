import { useMemo, useState } from 'react';
import { Copy, Check, Download, Search, PackageCheck } from 'lucide-react';
import { ASSET_MANIFEST, ASSET_LIST_MD } from '../data/sources';
import { downloadTextBlob } from '../lib/bundles';
import { downloadSourceFile } from '../lib/downloadGodot';

interface BItem {
  name: string;
  res: string;
  status: 'included' | 'placeholder';
  spec: string;
  tool: string;
  prompt: string;
  notes?: string;
  purpose?: string;
  search?: string;
  group?: string;
  prompt_added?: boolean;
}

const flatItems: { item: BItem; tabKey: string }[] = [];
const TABS: { key: string; label: string; items: BItem[] }[] = [
  { key: 'SEC1', label: '1 · Parchment UI', items: ASSET_MANIFEST.image_sections[0].items },
  { key: 'SEC2', label: '2 · Dungeon Tiles', items: ASSET_MANIFEST.image_sections[1].items },
  { key: 'SEC3', label: '3 · Tokens', items: ASSET_MANIFEST.image_sections[2].items },
  { key: 'SEC4', label: '4 · Ambience (.ogg)', items: ASSET_MANIFEST.ambience_section.items },
  { key: 'SEC5', label: '5 · SFX Cues (22)', items: ASSET_MANIFEST.sfx_section.items },
  { key: 'OVERLAY', label: 'Appendix · Armor/Weapon Overlays', items: ASSET_MANIFEST.companion_overlays.items },
];
for (const t of TABS) for (const item of t.items) flatItems.push({ item: item as BItem, tabKey: t.key });

const COUNTS = ASSET_MANIFEST.counts;

export default function ManifestBrowser() {
  const [tabFilter, setTabFilter] = useState<string>('all');
  const [statusFilter, setStatusFilter] = useState<'all' | 'included' | 'placeholder'>('all');
  const [query, setQuery] = useState('');
  const [copied, setCopied] = useState('');
  const [openPrompts, setOpenPrompts] = useState<Record<string, boolean>>({});

  const copy = async (text: string, key: string) => {
    try { await navigator.clipboard.writeText(text); } catch { /* ignore */ }
    setCopied(key);
    setTimeout(() => setCopied((c) => (c === key ? '' : c)), 1500);
  };

  const filtered = useMemo(() => {
    const q = query.trim().toLowerCase();
    return flatItems.filter(({ item, tabKey }) => {
      if (tabFilter !== 'all' && tabFilter !== tabKey) return false;
      if (statusFilter !== 'all' && item.status !== statusFilter) return false;
      if (q) {
        const hay = `${item.name} ${item.res} ${item.prompt} ${item.notes || ''} ${item.spec} ${item.purpose || ''} ${item.group || ''} ${item.search || ''}`.toLowerCase();
        if (!hay.includes(q)) return false;
      }
      return true;
    });
  }, [tabFilter, statusFilter, query]);

  const placeholdersOnlyCount = flatItems.filter((x) => x.item.status === 'placeholder').length;

  return (
    <div className="space-y-5">
      <div className="codex-card p-5 space-y-4">
        <div className="flex flex-wrap items-start justify-between gap-4">
          <div>
            <h2 className="font-display text-2xl text-[#f5e2bd]">Your ASSET_LIST.md — Live Repo Status &amp; Prompts</h2>
            <p className="text-[15px] text-[#d8c19b] mt-1 max-w-3xl leading-relaxed">
              Matches your curated spec: Sections 1–5 with your exact paths, sizes, NinePatch margins and <strong>{COUNTS.user_provided_prompts} verbatim prompts</strong> ({COUNTS.user_provided_prompts - 5} image + 5 ACE-Step), plus <strong>{COUNTS.added_prompts_for_missing_rows}</strong> clearly marked added prompts for table rows without a bullet prompt.
            </p>
          </div>
          <div className="flex flex-wrap gap-2">
            <button className="btn-gold-dark px-3.5 py-2 rounded-md text-xs font-semibold flex items-center gap-2" onClick={() => downloadTextBlob('ASSET_LIST.md', ASSET_LIST_MD, 'text/markdown;charset=utf-8')}>
              <Download size={14} /> Download ASSET_LIST.md
            </button>
            <button
              className="btn-outline-gold px-3 py-2 rounded-md text-xs font-semibold flex items-center gap-1.5"
              onClick={() => downloadSourceFile('asset_manifest.json', JSON.stringify(ASSET_MANIFEST, null, 2))}
            >
              <Download size={14} /> asset_manifest.json
            </button>
          </div>
        </div>

        <div className="grid grid-cols-2 md:grid-cols-4 gap-3">
          <div className="codex-card-light p-3 text-center">
            <div className="font-display text-2xl text-[#9fe3a8]">{COUNTS.core_image_included}</div>
            <div className="text-xs text-[#d5be95]">Core images INCLUDED on disk (11 PNG + 1 WebP)</div>
          </div>
          <div className="codex-card-light p-3 text-center">
            <div className="font-display text-2xl text-[#f0cf82]">{COUNTS.core_image_placeholder}</div>
            <div className="text-xs text-[#d5be95]">Core image placeholders (mic, 4 props, 3 token/portrait)</div>
          </div>
          <div className="codex-card-light p-3 text-center">
            <div className="font-display text-2xl text-[#f0cf82]">{COUNTS.audio_total}</div>
            <div className="text-xs text-[#d5be95]">.ogg placeholders ({COUNTS.ambience_total} ambience + {COUNTS.sfx_total} SFX) · 0 fake audio</div>
          </div>
          <div className="codex-card-light p-3 text-center">
            <div className="font-display text-2xl text-[#9fe3a8]">{COUNTS.overlay_companion_total}</div>
            <div className="text-xs text-[#d5be95]">Optional armor/weapon overlay placeholders (Appendix)</div>
          </div>
        </div>

        <div className="codex-card-light p-3 text-[12.5px] text-[#e6d1ab] leading-relaxed">
          <strong>Standards honored:</strong> Tile grid <strong>256×256 px per 5-ft square</strong> (512² textures give 2× high-DPI detail), UI NinePatch margins (<strong>48px</strong> panels/frames, <strong>32px</strong> buttons), `.webp` lossy for full-screen menu bg (`quality=88`), true alpha on frames/props/miniatures, `.ogg` <strong>Vorbis 44.1 kHz q5</strong> ambience 90–120s stereo loops (ACE-Step 1.5 verbatim prompts) and SFX 0.5–6s at `-1 dB` peak from real CC0 foley.
        </div>

        <div className="flex flex-wrap items-center gap-2">
          <div className="flex flex-wrap rounded-md overflow-hidden border border-[#c89d45]/40">
            {([
              ['all', 'Any status'],
              ['included', `Included now (${COUNTS.core_image_included})`],
              ['placeholder', 'Placeholders only'],
            ] as const).map(([k, label]) => (
              <button key={k} className={`px-3 py-1.5 text-xs font-semibold ${statusFilter === k ? 'btn-gold-dark' : 'bg-black/40 text-[#dbc398]'}`} onClick={() => setStatusFilter(k)}>
                {label}
              </button>
            ))}
          </div>
          <button className="btn-outline-gold px-3 py-1.5 rounded-md text-xs font-semibold ml-auto" onClick={() => copy(flatItems.filter(({ item }) => item.status === 'placeholder').map(({ item }) => item.res).join('\n'), 'all-ph')}>
            {copied === 'all-ph' ? 'Copied paths!' : `Copy all ${placeholdersOnlyCount} placeholder paths here`}
          </button>
        </div>

        <div className="relative">
          <Search size={15} className="absolute left-3 top-1/2 -translate-y-1/2 text-[#b58d4d]" />
          <input
            className="w-full pl-9 pr-3 py-2 rounded-md bg-black/45 border border-[#c89d45]/35 text-[#f4e3c2] text-sm font-body outline-none focus:border-[#e2c277]"
            placeholder="Search paths, prompts, CC0 tags… (e.g. chainmail, goblin, water, dice)"
            value={query}
            onChange={(e) => setQuery(e.target.value)}
          />
        </div>

        <div className="flex flex-wrap gap-1.5">
          <button className={`px-2.5 py-1.5 rounded text-[11px] ${tabFilter === 'all' ? 'btn-gold-dark' : 'btn-outline-gold'}`} onClick={() => setTabFilter('all')}>
            All sections ({flatItems.length})
          </button>
          {TABS.map((t) => (
            <button
              key={t.key}
              className={`px-2.5 py-1.5 rounded text-[11px] ${tabFilter === t.key ? 'btn-gold-dark' : 'btn-outline-gold'}`}
              onClick={() => setTabFilter(t.key)}
            >
              {t.label.split(' · ')[1] || t.label} ({t.items.length})
            </button>
          ))}
        </div>
      </div>

      <div className="flex flex-wrap items-center justify-between text-xs text-[#d4bc91] px-1">
        <span>Showing <strong>{filtered.length}</strong> entries ({TABS[0].label.split(' · ')[0]}–5 + Appendix overlays)</span>
        <span className="flex items-center gap-1.5"><PackageCheck size={13} className="text-emerald-300" /> Only real files on disk are marked Included</span>
      </div>

      <div className="grid md:grid-cols-2 xl:grid-cols-3 gap-4">
        {filtered.map(({ item, tabKey }) => {
          const key = item.res;
          const isOpen = !!openPrompts[key];
          const isInc = item.status === 'included';
          const isAudio = item.res.startsWith('res://assets/audio/');
          return (
            <div key={key} className="codex-card overflow-hidden flex flex-col">
              <div className="p-3.5 border-b border-[#c89d45]/20 flex items-start gap-3" style={{ background: isInc ? 'rgba(53, 32, 16, 0.72)' : 'rgba(33, 21, 14, 0.92)' }}>
                {isInc && !isAudio ? (
                  <div className="w-16 h-16 rounded shrink-0 flex items-center justify-center bg-black/40 border border-[#c89d45]/35 p-1 overflow-hidden">
                    <img src={item.res.replace('res://', '')} alt={item.name} className="max-w-full max-h-full object-contain" />
                  </div>
                ) : (
                  <div className="w-16 h-16 rounded shrink-0 flex flex-col items-center justify-center text-center border border-[#c89d45]/25 px-1" style={{ background: isAudio ? 'rgba(60, 26, 22, 0.55)' : 'rgba(56, 38, 22, 0.5)' }}>
                    <span className="font-display text-[10px] text-[#f1cf86]">{isAudio ? '.OGG' : (item.name.endsWith('.webp') ? '.WEBP' : '.PNG')}</span>
                    <span className="text-[8px] text-[#cbb082] leading-tight">PLACEHOLDER</span>
                  </div>
                )}
                <div className="min-w-0 flex-1">
                  <div className="flex flex-wrap items-center gap-1.5 mb-1">
                    {isInc ? (
                      <span className="text-[10px] font-bold px-1.5 py-0.5 rounded bg-emerald-950/70 text-emerald-300 border border-emerald-600/30">INCLUDED</span>
                    ) : (
                      <span className="text-[10px] font-bold px-1.5 py-0.5 rounded bg-amber-950/70 text-amber-200 border border-amber-600/35">PLACEHOLDER</span>
                    )}
                    {item.group && <span className="text-[10px] px-1.5 py-0.5 rounded bg-black/40 text-[#d9bd8c]">{item.group}</span>}
                    {item.prompt_added && <span className="text-[10px] px-1.5 py-0.5 rounded bg-[#3b2a16] text-[#f0d295]">Prompt added for row</span>}
                    {tabKey === 'OVERLAY' && <span className="text-[10px] px-1.5 py-0.5 rounded bg-black/40 text-[#d4bc91]">Appendix</span>}
                  </div>
                  <div className="font-display text-[14px] text-[#f7e4bc] break-words leading-tight">{item.name}</div>
                  <div className="font-code text-[10px] text-[#cbb083] break-all mt-1">{item.res}</div>
                </div>
              </div>

              <div className="p-3.5 flex-1 flex flex-col gap-2 text-[12.5px] text-[#e6d1ab]">
                <div className="font-semibold text-[#f0d08b]">{item.spec}</div>
                {item.purpose && <div className="text-[12px] text-[#f2e0be]"><strong>Purpose:</strong> {item.purpose}</div>}
                {item.notes && <p className="text-[11.5px] leading-snug text-[#d3bc95]">{item.notes}</p>}

                <div className="mt-auto pt-1">
                  <button
                    className="w-full text-left text-xs py-1.5 px-2.5 rounded bg-black/35 border border-[#c89d45]/25 text-[#e8cb90] font-semibold"
                    onClick={() => setOpenPrompts((prev) => ({ ...prev, [key]: !prev[key] }))}
                  >
                    {isOpen ? (isAudio ? 'Hide spec / search' : 'Hide prompt ▲') : (isAudio ? (tabKey === 'SEC4' ? 'Show ACE-Step prompt ▼' : 'Show foley target ▼') : 'Show full prompt ▼')}
                  </button>
                  {isOpen && (
                    <div className="mt-2 text-[11.5px] leading-relaxed p-2.5 rounded bg-black/45 border border-[#c89d45]/20 text-[#efe0c3] select-text space-y-1.5">
                      <p>{item.prompt}</p>
                      {item.search && <p className="font-code text-[10.5px] text-[#a9ddb0]">CC0 search: {item.search}</p>}
                    </div>
                  )}
                </div>

                <div className="grid grid-cols-2 gap-2 pt-1">
                  <button className="btn-outline-gold py-1.5 rounded text-[11px] flex items-center justify-center gap-1" onClick={() => copy(item.res, key)}>
                    {copied === key ? <Check size={12} className="text-emerald-300" /> : <Copy size={12} />} {copied === key ? 'Copied' : 'Path'}
                  </button>
                  <button className="btn-gold-dark py-1.5 rounded text-[11px] flex items-center justify-center gap-1" onClick={() => copy(item.prompt, key + ':p')}>
                    {copied === key + ':p' ? <Check size={12} /> : <Copy size={12} />} {isAudio && tabKey === 'SEC4' ? 'Copy ACE prompt' : 'Prompt'}
                  </button>
                </div>
              </div>
            </div>
          );
        })}
      </div>
    </div>
  );
}
