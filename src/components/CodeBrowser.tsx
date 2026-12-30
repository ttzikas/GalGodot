import { useMemo, useState } from 'react';
import { Copy, Download, Check, Search, FolderOpen } from 'lucide-react';
import { SOURCE_FILES, type SourceFile } from '../data/sources';
import { downloadSourceFile } from '../lib/downloadGodot';
import { downloadTextBlob } from '../lib/bundles';

export default function CodeBrowser() {
  const [selectedPath, setSelectedPath] = useState('scenes/main_menu/main_menu.gd');
  const [groupFilter, setGroupFilter] = useState<string>('All');
  const [fileQuery, setFileQuery] = useState('');
  const [lineQuery, setLineQuery] = useState('');
  const [copied, setCopied] = useState(false);

  const groups = useMemo(() => ['All', ...Array.from(new Set(SOURCE_FILES.map((s) => s.group)))], []);

  const filesInSidebar = useMemo(() => {
    return SOURCE_FILES.filter((f) => {
      if (groupFilter !== 'All' && f.group !== groupFilter) return false;
      if (fileQuery && !(f.zipPath.toLowerCase().includes(fileQuery.toLowerCase()) || f.label.toLowerCase().includes(fileQuery.toLowerCase()))) return false;
      return true;
    });
  }, [groupFilter, fileQuery]);

  const current: SourceFile = SOURCE_FILES.find((f) => f.zipPath === selectedPath) || SOURCE_FILES[0];
  const lines = useMemo(() => current.content.replace(/\n$/, '').split('\n'), [current]);
  const matches = useMemo(() => {
    if (!lineQuery.trim()) return [];
    const q = lineQuery.toLowerCase();
    return lines.map((l, i) => ({ idx: i, text: l })).filter((x) => x.text.toLowerCase().includes(q));
  }, [lines, lineQuery]);

  const copyCode = async () => {
    try { await navigator.clipboard.writeText(current.content); } catch { /* ignore */ }
    setCopied(true);
    setTimeout(() => setCopied(false), 1400);
  };

  return (
    <div className="space-y-4">
      <div className="codex-card p-5">
        <h2 className="font-display text-2xl text-[#f5e2bd]">Complete Godot 4 Folder Structure &amp; Source</h2>
        <p className="text-[15px] text-[#d8c19b] mt-1 leading-relaxed">
          Every file below is embedded verbatim and shipped inside <code className="font-code text-xs text-[#eccb7d]">TableChronicle-Phase1-Godot.zip</code> (71 files total once PNGs, fonts, licenses &amp; examples are included).
          The Godot project lives at the zip root (<code className="font-code text-xs text-[#eccb7d]">project.godot</code> directly in the unzipped folder).
        </p>

        <div className="mt-4 grid md:grid-cols-2 gap-3 text-[12.5px]">
          <div className="codex-card-light p-3 font-code text-[11.5px] leading-relaxed text-[#e9d5ad] whitespace-pre">
{`TableChronicle-Phase1-Godot.zip
├── project.godot              config, GL Compat, autoloads
├── export_presets.cfg         Android + Web (thread_support=false)
├── scenes/
│   ├── main_menu/  main_menu.tscn + main_menu.gd
│   └── room/       room.tscn + room.gd
├── scripts/
│   ├── core/       save_store.gd, web_file_bridge.gd
│   └── ui/         parchment_theme.gd
└── networking/     net_session.gd, room_code.gd, ...`}
          </div>
          <div className="codex-card-light p-3 font-code text-[11.5px] leading-relaxed text-[#e9d5ad] whitespace-pre">
{`├── assets/
│   ├── images/     11 .png + 1 .webp organized folders
│   ├── fonts/      3 .ttf + OFL licenses
│   ├── audio/      ambience/ & sfx/ placeholders
│   └── asset_manifest.json
├── schemas/        8 Draft 2020-12 schemas
├── examples/       9 sample JSON files (validated)
├── tests/  tools/  headless tests + validators
└── docs/           NETWORKING_AND_DATA_SCHEMA.md`}
          </div>
        </div>
      </div>

      <div className="flex flex-wrap gap-1.5">
        {groups.map((g) => (
          <button
            key={g}
            className={`px-2.5 py-1.5 rounded text-[11px] font-semibold ${groupFilter === g ? 'btn-gold-dark' : 'btn-outline-gold'}`}
            onClick={() => setGroupFilter(g)}
          >
            {g}{g !== 'All' ? ` (${SOURCE_FILES.filter((f) => f.group === g).length})` : ` (${SOURCE_FILES.length})`}
          </button>
        ))}
      </div>

      <div className="grid lg:grid-cols-[310px_1fr] gap-4 items-start">
        <div className="codex-card p-3 space-y-2 lg:max-h-[74vh] lg:overflow-y-auto">
          <div className="relative">
            <Search size={13} className="absolute left-2.5 top-1/2 -translate-y-1/2 text-[#b58d4d]" />
            <input
              className="w-full pl-8 pr-2 py-1.5 rounded bg-black/40 border border-[#c89d45]/30 text-xs text-[#f4e2c0] outline-none"
              placeholder="Filter file names…"
              value={fileQuery}
              onChange={(e) => setFileQuery(e.target.value)}
            />
          </div>
          <div className="space-y-0.5">
            {filesInSidebar.map((f) => {
              const active = f.zipPath === current.zipPath;
              return (
                <button
                  key={f.zipPath}
                  onClick={() => { setSelectedPath(f.zipPath); setLineQuery(''); }}
                  className={`w-full text-left px-2.5 py-2 rounded text-xs leading-snug transition-colors ${active ? 'bg-[#6b1f1a] text-[#fff0cf] border border-[#e2c277]/70' : 'text-[#e3cfa8] hover:bg-[#c89d45]/15'}`}
                >
                  <div className="font-code text-[11.5px] break-all">{f.zipPath}</div>
                  <div className={`text-[10px] ${active ? 'text-[#f2d59a]' : 'text-[#b99c6d]'}`}>{f.group}</div>
                </button>
              );
            })}
            {filesInSidebar.length === 0 && <div className="p-3 text-xs text-[#c9ad80] flex items-center gap-2"><FolderOpen size={14} /> No files match filter.</div>}
          </div>
        </div>

        <div className="codex-card overflow-hidden">
          <div className="p-3.5 flex flex-wrap items-center justify-between gap-3 border-b border-[#c89d45]/25" style={{ background: 'rgba(46,28,15,0.95)' }}>
            <div className="min-w-0">
              <div className="font-code text-xs text-[#f2d084] break-all">{current.resPath}</div>
              <div className="text-[11px] text-[#c6a87a]">Zip path: {current.zipPath} · {lines.length} lines · {current.content.length.toLocaleString()} chars</div>
            </div>
            <div className="flex flex-wrap gap-2 items-center">
              <input
                className="px-2.5 py-1.5 rounded bg-black/45 border border-[#c89d45]/35 text-xs text-[#f5e2c0] outline-none w-44"
                placeholder="Find in file…"
                value={lineQuery}
                onChange={(e) => setLineQuery(e.target.value)}
              />
              <button className="btn-outline-gold px-2.5 py-1.5 rounded text-xs flex items-center gap-1" onClick={copyCode}>
                {copied ? <Check size={12} /> : <Copy size={12} />} {copied ? 'Copied' : 'Copy'}
              </button>
              <button className="btn-gold-dark px-2.5 py-1.5 rounded text-xs flex items-center gap-1" onClick={() => downloadSourceFile(current.zipPath, current.content)}>
                <Download size={12} /> File
              </button>
            </div>
          </div>

          {lineQuery.trim() ? (
            <div className="max-h-[65vh] overflow-auto bg-[#120b07] p-3 font-code text-xs text-[#f1dec0]">
              <div className="text-[#d6ad5d] mb-2">{matches.length} matching lines for &quot;{lineQuery}&quot;:</div>
              {matches.map(({ idx, text }) => (
                <div key={idx} className="flex gap-3 py-0.5 border-b border-white/5">
                  <span className="w-12 shrink-0 text-right text-[#9d7c4c] select-none">{idx + 1}</span>
                  <span className="whitespace-pre-wrap break-all text-[#f5d48b]">{text || ' '}</span>
                </div>
              ))}
            </div>
          ) : (
            <pre className="max-h-[65vh] overflow-auto bg-[#120b07] p-4 font-code text-[12px] leading-[1.6] text-[#efe1c8] m-0">
              {lines.map((l, i) => `${String(i + 1).padStart(4, ' ')}  ${l}`).join('\n')}
            </pre>
          )}
        </div>
      </div>

      <div className="flex flex-wrap gap-3">
        <button className="btn-outline-gold px-4 py-2 rounded-md text-xs font-semibold" onClick={() => {
          downloadTextBlob('project.godot', SOURCE_FILES.find((f) => f.zipPath === 'project.godot')!.content, 'text/plain');
        }}>
          Download project.godot only
        </button>
        <span className="text-xs text-[#cbb085] self-center">Prefer one package? Use “Download Godot Project (.zip)” in the top bar.</span>
      </div>
    </div>
  );
}
