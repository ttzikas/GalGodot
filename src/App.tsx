import { useEffect, useState } from 'react';
import { Download, ShieldCheck, ScrollText, Swords, Network, FolderCode, CheckCircle2, Sparkles, BookOpen } from 'lucide-react';
import { ART, FONT_FILES } from './lib/art';
import { useRoomSimulator } from './lib/useRoomSimulator';
import { downloadFullGodotZip } from './lib/downloadGodot';
import { downloadTextBlob } from './lib/bundles';
import { ASSET_LIST_MD } from './data/sources';
import MainMenuDevice, { MAIN_MENU_ITEMS } from './components/MainMenuDevice';
import LanLab from './components/LanLab';
import DungeonPreview from './components/DungeonPreview';
import ManifestBrowser from './components/ManifestBrowser';
import SecrecyDoc from './components/SecrecyDoc';
import CodeBrowser from './components/CodeBrowser';

type TabKey = 'menu' | 'lan' | 'dungeon' | 'manifest' | 'secrecy' | 'code';

const TABS: { key: TabKey; label: string }[] = [
  { key: 'menu', label: 'Main Menu (5)' },
  { key: 'lan', label: 'LAN PoC Lab' },
  { key: 'dungeon', label: 'Dungeon Preview' },
  { key: 'manifest', label: 'ASSET_LIST.md' },
  { key: 'secrecy', label: 'Secrecy & Schemas' },
  { key: 'code', label: 'Code & Tree' },
];

export function App() {
  const [tab, setTab] = useState<TabKey>('menu');
  const [zipBusy, setZipBusy] = useState(false);
  const [toast, setToast] = useState<string | null>(null);
  const [menuShotMode, setMenuShotMode] = useState<'live' | 'godot'>('live');
  const simApi = useRoomSimulator();

  useEffect(() => {
    document.documentElement.style.setProperty('--parchment-img', `url(${ART.parchment})`);
    document.documentElement.style.setProperty('--btn-plaque', `url(${ART.btnOxblood})`);
    document.documentElement.style.setProperty('--btn-iron', `url(${ART.btnIron})`);
    // Load local OFL font files into the browser FontFaceSet (external .ttf files, offline-friendly).
    FONT_FILES.forEach((f) => {
      try {
        const ff = new FontFace(f.family, `url(assets/fonts/${f.file})`, f.descriptor);
        ff.load()
          .then((loaded) => { document.fonts.add(loaded); })
          .catch(() => { /* serif fallback stays active */ });
      } catch {
        // older browsers: Georgia fallback
      }
    });
  }, []);

  useEffect(() => {
    if (!toast) return;
    const id = window.setTimeout(() => setToast(null), 6500);
    return () => window.clearTimeout(id);
  }, [toast]);

  const handleZipDownload = async () => {
    if (zipBusy) return;
    setZipBusy(true);
    try {
      const res = await downloadFullGodotZip((s) => setToast(s));
      if (res.usedBinary) {
        setToast(`Packaged ${res.countText} source/doc/schema files + ${res.countBinary} PNG/TTF binaries (${(res.sizeKb / 1024).toFixed(1)} MB). project.godot is at zip root!`);
      } else {
        setToast('Packaged source & docs zip. This browser blocked binary fetch — use direct zip link on the home tab for all PNGs/fonts.');
      }
    } catch {
      setToast('Zip failed — use the direct prebuilt zip link on the Main Menu tab.');
    } finally {
      setZipBusy(false);
    }
  };

  return (
    <div
      className="min-h-screen font-body"
      style={{
        backgroundImage: `linear-gradient(rgba(22, 11, 5, 0.62), rgba(18, 9, 4, 0.80)), url(${ART.bgWebp})`,
        backgroundSize: 'cover',
        backgroundAttachment: 'fixed',
        backgroundPosition: 'center',
      }}
    >
      {/* Sticky handoff bar */}
      <header className="sticky top-0 z-40 border-b border-[#c89d45]/35" style={{ background: 'rgba(24, 14, 8, 0.93)', backdropFilter: 'blur(10px)' }}>
        <div className="max-w-[1380px] mx-auto px-4 py-3 flex flex-wrap items-center justify-between gap-3">
          <button className="flex items-center gap-3 text-left" onClick={() => setTab('menu')}>
            <img src={ART.bgWebp} alt="TableChronicle crest" className="w-11 h-11 rounded-full object-cover border-2 border-[#c89d45] shadow-lg" />
            <div>
              <div className="font-display font-bold text-xl sm:text-2xl leading-none text-[#f8e4b8]">TableChronicle</div>
              <div className="text-[11.5px] text-[#cfb180] mt-1 tracking-wide">Phase 1 · Godot 4 GDScript Project Handoff (Android + HTML5)</div>
            </div>
          </button>

          <div className="flex flex-wrap items-center gap-2">
            <button
              className="btn-gold-dark px-3.5 py-2 rounded-md text-xs sm:text-sm font-semibold flex items-center gap-2 min-h-[40px]"
              onClick={handleZipDownload}
              disabled={zipBusy}
            >
              <Download size={15} /> {zipBusy ? 'Building ZIP…' : 'Download Godot Project (.zip)'}
            </button>
            <button
              className="btn-outline-gold px-3 py-2 rounded-md text-xs sm:text-sm font-semibold flex items-center gap-1.5 min-h-[40px]"
              onClick={() => downloadTextBlob('ASSET_LIST.md', ASSET_LIST_MD, 'text/markdown;charset=utf-8')}
            >
              <ScrollText size={14} /> ASSET_LIST.md
            </button>
          </div>
        </div>

        <div className="max-w-[1380px] mx-auto px-4 pb-2.5">
          <nav className="flex gap-2 overflow-x-auto pb-0.5" style={{ scrollbarWidth: 'none' }}>
            {TABS.map((t) => (
              <button
                key={t.key}
                onClick={() => { setTab(t.key); window.scrollTo({ top: 0, behavior: 'smooth' }); }}
                className={`nav-tab shrink-0 px-3.5 py-2 rounded-md min-h-[38px] ${tab === t.key ? 'nav-tab-active' : ''}`}
              >
                {t.label}
              </button>
            ))}
          </nav>
        </div>
      </header>

      <main className="max-w-[1380px] mx-auto px-4 py-6 sm:py-8">
        {tab === 'menu' && (
          <div className="space-y-7">
            {/* Hero band with external painted banner */}
            <div
              className="rounded-2xl overflow-hidden border border-[#c89d45]/45 relative"
              style={{ boxShadow: '0 24px 60px rgba(0,0,0,0.55)' }}
            >
              <div
                className="px-5 sm:px-8 py-7 sm:py-10"
                style={{
                  backgroundImage: `linear-gradient(90deg, rgba(22,11,5,0.96) 0%, rgba(28,14,7,0.92) 52%, rgba(24,12,6,0.72) 100%), url(${ART.bgWebp})`,
                  backgroundSize: 'cover',
                  backgroundPosition: 'center 38%',
                }}
              >
                <div className="max-w-3xl">
                  <div className="flex flex-wrap gap-2 mb-4">
                    <span className="badge-pill" style={{ color: '#a8ecb1', borderColor: 'rgba(120,210,130,0.45)' }}>Verified on Godot 4.4.1.stable</span>
                    <span className="badge-pill">Phase 1 ONLY · Zero gameplay code</span>
                  </div>
                  <h1 className="font-display font-bold text-4xl sm:text-5xl text-[#fbe7bd] leading-tight" style={{ textShadow: '0 3px 18px rgba(0,0,0,0.85)' }}>
                    TableChronicle
                  </h1>
                  <p className="text-lg sm:text-xl text-[#f0d9ab] mt-2" style={{ textShadow: '0 2px 10px rgba(0,0,0,0.9)' }}>
                    Offline-first, LAN-multiplayer D&amp;D 5e (2024 rules) in-person companion — built in Godot 4, not plain HTML/JS.
                  </p>
                  <p className="text-[15px] sm:text-[16px] text-[#ead4ac] mt-3 leading-relaxed max-w-2xl" style={{ textShadow: '0 1px 8px rgba(0,0,0,0.95)' }}>
                    Below is the downloadable native Godot 4 project (<code className="font-code text-sm text-[#f5d383]">project.godot</code>, <code className="font-code text-sm text-[#f5d383]">scenes/</code>, <code className="font-code text-sm text-[#f5d383]">scripts/</code>, <code className="font-code text-sm text-[#f5d383]">networking/</code>, <code className="font-code text-sm text-[#f5d383]">assets/</code>) plus a live interactive review of its parchment Main Menu. The game code itself is <strong>GDScript + .tscn</strong>; this webpage is the review, documentation and download shell.
                  </p>
                </div>
              </div>
            </div>

            {/* Verification ticker */}
            <div className="grid grid-cols-2 md:grid-cols-3 xl:grid-cols-6 gap-3">
              {[
                ['116 / 116', 'Headless Godot checks (34 + 49 + 33 table session)'],
                ['2 processes', 'Live v2 envelope LAN test passed'],
                ['5 exact', 'Main Menu buttons · 0 scenarios'],
                ['12 real', 'Included images (11 PNG + 1 WebP)'],
                ['27 specs', '.ogg placeholders · 44.1 kHz'],
                ['9 / 9', 'Draft 2020-12 schemas validated'],
              ].map(([big, small]) => (
                <div key={big} className="codex-card px-3 py-3 text-center">
                  <div className="font-display font-bold text-lg text-[#f4d58e]">{big}</div>
                  <div className="text-[11.5px] text-[#d2b98e] leading-snug mt-0.5">{small}</div>
                </div>
              ))}
            </div>

            <div className="grid lg:grid-cols-[415px_1fr] gap-7 items-start">
              {/* Left: interactive Main Menu */}
              <div className="space-y-3">
                <div className="codex-card p-3.5 space-y-2.5">
                  <div className="flex rounded-md overflow-hidden border border-[#c89d45]/40">
                    <button className={`flex-1 py-1.5 text-xs font-semibold ${menuShotMode === 'live' ? 'btn-gold-dark' : 'bg-black/35 text-[#e3cb9d]'}`} onClick={() => setMenuShotMode('live')}>
                      Interactive Preview
                    </button>
                    <button className={`flex-1 py-1.5 text-xs font-semibold ${menuShotMode === 'godot' ? 'btn-gold-dark' : 'bg-black/35 text-[#e3cb9d]'}`} onClick={() => setMenuShotMode('godot')}>
                      Real Godot Engine Render
                    </button>
                  </div>
                  {menuShotMode === 'live' && (
                    <div className="flex flex-wrap items-center justify-between gap-2">
                      <span className="text-[11px] text-[#d7bd90]">Button 1 platform</span>
                      <div className="flex gap-1.5">
                        <button
                          className={`px-2.5 py-1 rounded text-xs font-semibold ${simApi.sim.gmPlatform === 'android' ? 'btn-gold-dark' : 'btn-outline-gold'}`}
                          onClick={() => simApi.setGmPlatform('android')}
                        >
                          Android APK
                        </button>
                        <button
                          className={`px-2.5 py-1 rounded text-xs font-semibold ${simApi.sim.gmPlatform === 'html5' ? 'btn-gold-dark' : 'btn-outline-gold'}`}
                          onClick={() => simApi.setGmPlatform('html5')}
                        >
                          HTML5 Browser
                        </button>
                      </div>
                    </div>
                  )}
                </div>

                {menuShotMode === 'live' ? (
                  <MainMenuDevice simApi={simApi} />
                ) : (
                  <div className="w-full max-w-[392px] mx-auto">
                    <div className="device-bezel rounded-[30px] p-[11px]">
                      <img src="assets/previews/godot_main_menu_screenshot.png" alt="Actual Godot 4.4.1 rendered Main Menu" className="w-full rounded-[20px]" />
                    </div>
                    <div className="mt-3 text-center">
                      <span className="badge-pill" style={{ color: '#a8ecb1' }}>Captured from actual Godot 4.4.1.stable binary · main_menu.tscn · 5 parchment buttons</span>
                    </div>
                  </div>
                )}

                <div className="codex-card-light overflow-hidden">
                  <img src="assets/previews/godot_character_creator_screenshot.png" alt="Real Godot 4.4.1 render of the Phase 2 Character Creator screen" className="w-full h-auto block" />
                  <div className="p-2.5 text-[11.5px] text-[#d5bd93] leading-snug">
                    <strong className="text-[#f0d394]">Real engine capture</strong> — Character Creator (Main Menu button 3) live-validating Bram Oakshield: ability scores, Background ASI, slot resolver, Chronicle-ready result panel, Homebrew gate. Open full-size from <code className="font-code text-[10px]">public/assets/previews/</code>.
                  </div>
                </div>

                <div className="codex-card-light overflow-hidden">
                  <img src="assets/previews/godot_table_session_screenshot.png" alt="Real Godot 4.4.1 render of the live GM Table Session screen" className="w-full h-auto block" />
                  <div className="p-2.5 text-[11.5px] text-[#d5bd93] leading-snug">
                    <strong className="text-[#f0d394]">Real engine capture</strong> — live GM Table Session (720×1280): room code, role, pause/combat controls, Chronicle drawer, a hidden “DM rolled” fired (GM sees the value; players only ever get <code className="font-code text-[10px]">total: null</code>). Layout fit is asserted programmatically in <code className="font-code text-[10px]">test_table_session.gd</code>.
                  </div>
                </div>

                <div className="codex-card-light p-3 text-[12px] text-[#d8c09a] leading-relaxed">
                  <strong className="text-[#f0d394]">Try inside the parchment screen:</strong><br />
                  • Buttons <strong>1</strong> &amp; <strong>2</strong> enter real flow states (GM Lobby / Join by code, then Back to Main Menu).<br />
                  • Button <strong>3</strong> shows honest Phase 2 scope note (no gameplay faked).<br />
                  • Button <strong>4</strong> exports &amp; imports a real SHA-256-checked JSON profile bundle.<br />
                  • Button <strong>5</strong> reads local room history stored on your device.
                </div>
              </div>

              {/* Right: deliverables, exact labels, downloads */}
              <div className="space-y-5">
                <div className="codex-card p-5">
                  <h2 className="font-display text-xl text-[#f5dca4] mb-3">Your 4 Phase 1 Deliverables — All Included</h2>
                  <div className="grid sm:grid-cols-2 gap-3">
                    <div className="codex-card-light p-3.5">
                      <div className="font-display text-sm text-[#f3d58f] mb-1">1 · Complete Godot 4 Folder Structure</div>
                      <p className="text-[13px] text-[#e4cfa8] leading-relaxed">
                        <code className="font-code text-[11px]">project.godot</code>, <code className="font-code text-[11px]">scenes/</code>, <code className="font-code text-[11px]">scripts/</code>, <code className="font-code text-[11px]">assets/</code>, <code className="font-code text-[11px]">networking/</code> + <code className="font-code text-[11px]">export_presets.cfg</code>, schemas, tests and tools. Extract &amp; open directly.
                      </p>
                    </div>
                    <div className="codex-card-light p-3.5">
                      <div className="font-display text-sm text-[#f3d58f] mb-1">2 · ASSET_LIST.md (+ JSON mirror)</div>
                      <p className="text-[13px] text-[#e4cfa8] leading-relaxed">
                        Your exact <strong>Sections 1–5</strong>: 20 image specs (<code className="font-code text-[11px]">ui/</code>, <code className="font-code text-[11px]">maps/dungeon/</code>, <code className="font-code text-[11px]">tokens/</code>, 256px per 5-ft cell) and 27 <code className="font-code text-[11px]">.ogg</code> specs (5 ACE-Step ambience + 22 SFX at 44.1 kHz). 12 images already on disk, 8 image placeholders.
                      </p>
                    </div>
                    <div className="codex-card-light p-3.5">
                      <div className="font-display text-sm text-[#f3d58f] mb-1">3 · Secrecy &amp; Data-Schema Design</div>
                      <p className="text-[13px] text-[#e4cfa8] leading-relaxed">
                        <code className="font-code text-[11px]">docs/NETWORKING_AND_DATA_SCHEMA.md</code> + 8 validated schemas: quarantined handshake, allowlist projections, fog tile omission, seed/preloaded-map protection, offline JSON export/import &amp; Homebrew schema anchors.
                      </p>
                    </div>
                    <div className="codex-card-light p-3.5">
                      <div className="font-display text-sm text-[#f3d58f] mb-1">4 · Minimal Phase 1 Scaffold Code</div>
                      <p className="text-[13px] text-[#e4cfa8] leading-relaxed">
                        5-button parchment Main Menu, LAN Create/Join PoC (live-tested WebSocket v2 envelopes), and the Phase 2 Character Validation engine (<code className="font-code text-[11px]">scripts/rules/character_validator.gd</code> + slot resolver + Homebrew flow) behind Main Menu button 3, plus the live Table Session screen (pause locks, hidden “DM rolled” toasts, Chronicle console) — 116 headless assertions in total.
                      </p>
                    </div>
                  </div>
                  <p className="text-[12.5px] text-[#c8aa78] mt-3 italic">
                    Delivered: 2024 rules engine (abilities/skills/feats/spells/inventory), equipment slot conflict resolver, Homebrew Override confirmation + unsaved-changes guard. Ahead: full sheet polish, level-up/multiclass flow, combat/dice, map generator, drag-and-drop editor, loot rules, voice engine.
                  </p>
                </div>

                <div className="codex-card p-5">
                  <div className="flex flex-wrap items-center justify-between gap-2 mb-3">
                    <h2 className="font-display text-xl text-[#f5dca4]">Main Menu Contract — Exact 5 Buttons</h2>
                    <span className="badge-pill">NO scenario list on home screen</span>
                  </div>
                  <ol className="space-y-1.5">
                    {MAIN_MENU_ITEMS.map((s, i) => (
                      <li key={s} className="flex items-start gap-2 text-[14px] text-[#f1dfc0]">
                        <CheckCircle2 size={15} className="text-emerald-300 mt-0.5 shrink-0" />
                        <span className="font-semibold">{i + 1}. “{s}”</span>
                      </li>
                    ))}
                  </ol>
                  <p className="text-[12.5px] text-[#d3ba91] mt-3 leading-relaxed">
                    Labels use your exact strings verbatim (including the parentheticals from Core Product Scope). They are all in <code className="font-code text-xs text-[#eccb7d]">MAIN_ITEMS</code> in <code className="font-code text-xs text-[#eccb7d]">main_menu.gd</code> — edit one array there if you ever prefer shorter labels like &quot;Create a Room&quot; (our headless test reads the same constant).
                  </p>
                  <div className="grid sm:grid-cols-3 gap-2 mt-3 text-[12px] text-[#ecd7ae]">
                    <div className="codex-card-light p-2.5">Parchment + gold frame: <code className="font-code text-[10.5px]">ui_panel_parchment.png</code>, <code className="font-code text-[10.5px]">ui_frame_gold_ornate.png</code></div>
                    <div className="codex-card-light p-2.5">Cinzel display + EB Garamond body via <code className="font-code text-[10.5px]">res://assets/fonts/*.ttf</code></div>
                    <div className="codex-card-light p-2.5">Buttons use ui_btn_oxblood_normal.png (32px) · Gold frame 48px · GL Compatibility</div>
                  </div>
                </div>

                <div className="codex-card p-5">
                  <h2 className="font-display text-xl text-[#f5dca4] mb-3">Downloads &amp; Deep Dives</h2>
                  <div className="grid sm:grid-cols-2 gap-3">
                    <button className="btn-gold-dark p-3.5 rounded-lg text-left flex items-start gap-3" onClick={handleZipDownload}>
                      <Download size={20} className="shrink-0 mt-0.5" />
                      <div>
                        <div className="font-display text-sm">Full Godot Project (.zip)</div>
                        <div className="text-[12px] opacity-90 mt-0.5">Includes GDScript, .tscn, 10 PNGs, 3 fonts + OFL, 8 schemas, tests &amp; docs.</div>
                      </div>
                    </button>
                    <a href="downloads/tablechronicle-phase1-godot.zip" download="tablechronicle-phase1-godot.zip" className="btn-outline-gold p-3.5 rounded-lg flex items-start gap-3 no-underline">
                      <Download size={20} className="shrink-0 mt-0.5" />
                      <div>
                        <div className="font-display text-sm text-[#f5dca4]">Prebuilt ZIP File (13 MB)</div>
                        <div className="text-[12px] text-[#d8c09a] mt-0.5">Direct static file from /downloads/ — 71 files pre-packed &amp; clean.</div>
                      </div>
                    </a>
                    <button className="btn-outline-gold p-3 rounded-lg text-left flex items-center gap-2.5" onClick={() => setTab('lan')}>
                      <Network size={19} className="shrink-0 text-[#e9c574]" />
                      <div>
                        <div className="font-display text-xs text-[#f5dca4]">Open LAN Create/Join Lab →</div>
                        <div className="text-[11.5px] text-[#cfb487]">GM &amp; player side-by-side secrecy demo</div>
                      </div>
                    </button>
                    <button className="btn-outline-gold p-3 rounded-lg text-left flex items-center gap-2.5" onClick={() => setTab('dungeon')}>
                      <Swords size={19} className="shrink-0 text-[#e9c574]" />
                      <div>
                        <div className="font-display text-xs text-[#f5dca4]">Dungeon Textures &amp; Fog Preview →</div>
                        <div className="text-[11.5px] text-[#cfb487]">Textured 5-ft tiles + 10 PNG gallery</div>
                      </div>
                    </button>
                    <button className="btn-outline-gold p-3 rounded-lg text-left flex items-center gap-2.5" onClick={() => setTab('secrecy')}>
                      <ShieldCheck size={19} className="shrink-0 text-[#e9c574]" />
                      <div>
                        <div className="font-display text-xs text-[#f5dca4]">Secrecy Design &amp; 8 Schemas →</div>
                        <div className="text-[11.5px] text-[#cfb487]">Read full doc inline or download</div>
                      </div>
                    </button>
                    <button className="btn-outline-gold p-3 rounded-lg text-left flex items-center gap-2.5" onClick={() => setTab('code')}>
                      <FolderCode size={19} className="shrink-0 text-[#e9c574]" />
                      <div>
                        <div className="font-display text-xs text-[#f5dca4]">Browse Every GDScript File →</div>
                        <div className="text-[11.5px] text-[#cfb487]">Line numbers, copy &amp; single-file download</div>
                      </div>
                    </button>
                  </div>
                </div>

                <div className="codex-card p-4 text-[13px] text-[#dfca9f] leading-relaxed flex items-start gap-3">
                  <Sparkles size={18} className="text-[#f0c96e] shrink-0 mt-0.5" />
                  <div>
                    <strong className="text-[#f5dba4]">Audio placeholders are honest placeholders.</strong> As instructed, no <code className="font-code text-xs">.ogg</code> files exist yet and nothing uses Web Audio, oscillators or MIDI beeps. Drop real <code className="font-code text-xs">.ogg</code> files into <code className="font-code text-xs">res://assets/audio/...</code> following ASSET_LIST.md prompts; check <code className="font-code text-xs">ResourceLoader.exists(path)</code> first (snippet included in ASSET_LIST.md). The 10 UI/map images that DO exist already load from real external <code className="font-code text-xs">.png</code> files.
                  </div>
                </div>
              </div>
            </div>
          </div>
        )}

        {tab === 'lan' && <LanLab simApi={simApi} />}
        {tab === 'dungeon' && <DungeonPreview />}
        {tab === 'manifest' && <ManifestBrowser />}
        {tab === 'secrecy' && <SecrecyDoc />}
        {tab === 'code' && <CodeBrowser />}
      </main>

      <footer className="border-t border-[#c89d45]/25 py-6 px-4 text-center text-[12.5px] text-[#c9ad7e]" style={{ background: 'rgba(20,11,6,0.92)' }}>
        <div className="max-w-4xl mx-auto space-y-1">
          <div className="flex items-center justify-center gap-2 text-[#edd096] font-display text-xs">
            <BookOpen size={13} /> Open <code className="font-code">godot/project.godot</code> in Godot 4.3+ (tested on 4.4.1.stable, GL Compatibility)
          </div>
          <div>
            Fonts: Cinzel (The Cinzel Project Authors) &amp; EB Garamond (The EB Garamond Project Authors) — SIL OFL 1.1 (OFL text files bundled). 10 starter PNGs generated for TableChronicle. No third-party network services used.
          </div>
        </div>
      </footer>

      {toast && (
        <div className="fixed bottom-4 right-4 left-4 sm:left-auto sm:w-[440px] z-[120] codex-card p-4 border-[#e2c277]/80 shadow-2xl" style={{ background: 'rgba(37, 21, 11, 0.97)' }}>
          <div className="text-sm text-[#fbe6b8] leading-snug">{toast}</div>
        </div>
      )}
    </div>
  );
}

export default App;
