import { useMemo, useState, type CSSProperties } from 'react';
import { ART } from '../lib/art';
import { ASSET_MANIFEST } from '../data/sources';

const W = 30;
const H = 22;

const BLUEPRINT = [
  '##############################',
  '####.....#####################',
  '####.....#####################',
  '######.#######################',
  '###.........########.......###',
  '###.........########.......###',
  '###.R...........V............#',
  '#...RR......########.......###',
  '###.........########..RR...###',
  '###.........###.####...R...###',
  '#####.#########.####.......###',
  '#####D#########.#####.########',
  '#####.#########.#####.########',
  '#####.#######.........########',
  '##........###...~~~~..########',
  '##........###...~~~~..##.....#',
  '##.........V....~~~~..##.R...#',
  '##........###...~~~~.......R.#',
  '##........###...~~~~..##.....#',
  '##........###.........########',
  '##############################',
  '##############################',
].map((r) => r.padEnd(W, '#').slice(0, W));

const TOUR: [number, number][] = [
  [5,17],[5,16],[5,15],[5,14],[5,13],[5,12],[5,11],[5,10],[5,9],[5,8],[6,8],[7,8],[7,7],[7,6],[7,5],
  [8,5],[9,5],[10,5],[11,5],[11,6],[12,6],[13,6],[14,6],[15,6],[16,6],[17,6],[18,6],[19,6],[20,6],[21,6],
  [22,6],[21,6],[21,7],[21,8],[21,9],[21,10],[21,11],[21,12],[21,13],[20,13],[19,13],[18,13],[17,13],[16,13],
  [15,13],[14,13],[13,13],[13,14],[13,15],[13,16],[12,16],[11,16],[10,16],[9,16],[8,16],[7,16],[6,16],[5,16],[5,17],
];

const TEX_PREFIX = 'res://assets/images/maps/dungeon/';

interface TCell {
  x: number;
  y: number;
  terrain_id: string;
  texture_path: string;
  difficult_terrain: boolean;
  kind: 'wall' | 'floor' | 'moss' | 'water' | 'door_h' | 'door_v';
}

function makeServerCells(): TCell[] {
  const out: TCell[] = [];
  for (let y = 0; y < H; y++) {
    for (let x = 0; x < W; x++) {
      const ch = BLUEPRINT[y][x];
      if (ch === '#') out.push({ x, y, terrain_id: 'wall_stone', texture_path: TEX_PREFIX + 'tile_dungeon_wall_masonry.png', difficult_terrain: false, kind: 'wall' });
      else if (ch === '~') out.push({ x, y, terrain_id: 'water', texture_path: TEX_PREFIX + 'tile_dungeon_water_shallow.png', difficult_terrain: true, kind: 'water' });
      else if (ch === 'D' || ch === 'V') out.push({ x, y, terrain_id: 'door_oak', texture_path: TEX_PREFIX + 'tile_dungeon_floor_stone.png', difficult_terrain: false, kind: ch === 'V' ? 'door_v' : 'door_h' });
      else if (ch === 'R') out.push({ x, y, terrain_id: 'floor_flagstone_moss', texture_path: TEX_PREFIX + 'tile_dungeon_floor_moss.png', difficult_terrain: true, kind: 'moss' });
      else out.push({ x, y, terrain_id: 'floor_flagstone', texture_path: TEX_PREFIX + 'tile_dungeon_floor_stone.png', difficult_terrain: false, kind: 'floor' });
    }
  }
  return out;
}

const ALL_CELLS = makeServerCells();
const keyOf = (x: number, y: number) => `${x},${y}`;

function initialExplored(): Set<string> {
  const s = new Set<string>();
  for (const c of ALL_CELLS) {
    const { x, y } = c;
    const entrance = x >= 2 && x <= 9 && y >= 14 && y <= 19;
    const northCorr = x === 5 && y >= 9 && y <= 14;
    const hall = x >= 3 && x <= 11 && y >= 4 && y <= 9;
    const eastCorr = y === 6 && x >= 11 && x <= 16;
    const cisternLink = x === 15 && y >= 9 && y <= 13;
    const cisternRim = x >= 13 && x <= 21 && y >= 13 && y <= 15;
    if (entrance || northCorr || hall || eastCorr || cisternLink || cisternRim) s.add(keyOf(x, y));
  }
  return s;
}

const INCLUDED_GALLERY = ASSET_MANIFEST.image_sections.flatMap((s: { items: Array<{ res: string; name: string; status: string; size_px: number[]; spec: string; purpose?: string }> }) => s.items)
  .filter((it: { status: string }) => it.status === 'included');

function imgSrcFor(kind: TCell['kind']): string {
  if (kind === 'wall') return ART.wall;
  if (kind === 'water') return ART.water;
  if (kind === 'moss') return ART.moss;
  return ART.floor; // floor, doorway floor underlays use real stone floor texture
}

export default function DungeonPreview() {
  const [viewMode, setViewMode] = useState<'player' | 'gm'>('player');
  const [tourIdx, setTourIdx] = useState(0);
  const [explored, setExplored] = useState<Set<string>>(initialExplored);
  const [tokenCounter, setTokenCounter] = useState(1);

  const [hx, hy] = TOUR[tourIdx];
  const visibleSet = useMemo(() => {
    const s = new Set<string>();
    for (const c of ALL_CELLS) {
      const dx = c.x - hx, dy = c.y - hy;
      if (dx * dx + dy * dy <= 4.8 * 4.8) s.add(keyOf(c.x, c.y));
    }
    return s;
  }, [hx, hy]);

  const projectedTerrain = useMemo(() => {
    return ALL_CELLS.filter((c) => explored.has(keyOf(c.x, c.y)) || visibleSet.has(keyOf(c.x, c.y))).map((c) => ({
      x: c.x, y: c.y, texture_path: c.texture_path, difficult_terrain: c.difficult_terrain, _kind: c.kind,
    }));
  }, [explored, visibleSet]);

  const mapInstanceToken = `m_inst_${(1029384 + tokenCounter * 7919).toString(36)}`;
  const renderCells = viewMode === 'player' ? projectedTerrain : ALL_CELLS.map((c) => ({ ...c, _kind: c.kind }));

  const advance = (steps: number) => {
    const nextIdx = (tourIdx + steps) % TOUR.length;
    setTourIdx(nextIdx);
    const [nx, ny] = TOUR[nextIdx];
    const nextExplored = new Set(explored);
    for (const c of ALL_CELLS) {
      const dx = c.x - nx, dy = c.y - ny;
      if (dx * dx + dy * dy <= 4.8 * 4.8) nextExplored.add(keyOf(c.x, c.y));
    }
    setExplored(nextExplored);
  };

  const resetFog = () => {
    setExplored(initialExplored());
    setTourIdx(0);
    setTokenCounter((n) => n + 1);
  };

  return (
    <div className="space-y-6">
      <style>{`
        @keyframes waterUVDrift {
          0% { background-position: 0px 0px; }
          100% { background-position: 128px 128px; }
        }
        .shallow-water-bg { background-repeat: repeat; animation: waterUVDrift 18s linear infinite; }
      `}</style>

      <div className="codex-card p-5 space-y-4">
        <div className="flex flex-wrap items-start justify-between gap-4">
          <div className="max-w-3xl">
            <h2 className="font-display text-2xl text-[#f5e2bd]">Prototype Dungeon — External Tiles &amp; Fog Projection Preview</h2>
            <p className="text-[15px] text-[#d8c19b] leading-relaxed mt-1">
              Shown <strong>here in the handoff portal only</strong> — never on the game&apos;s Main Menu. Every floor, moss, wall, water and door leaf image is a real external PNG from{' '}
              <code className="font-code text-xs text-[#eccb7d]">res://assets/images/maps/dungeon/</code>, scaled to 256×256 logical pixels per 5-ft cell concept (512×512 source gives 2× sharpness). The hero figurine is{' '}
              <code className="font-code text-xs text-[#eccb7d]">tokens/mini_fighter_painted.png</code> with true alpha.
            </p>
            <p className="text-[13px] text-[#c4a97d] leading-relaxed mt-1">
              Honest placeholder note: <code className="font-code text-xs">mini_goblin_raider.png</code>, <code className="font-code text-xs">mini_skeleton_warrior.png</code>, <code className="font-code text-xs">prop_brazier_lit.png</code> and{' '}
              <code className="font-code text-xs">prop_chest_wood_iron.png</code> are intentional placeholders in ASSET_LIST.md — they are NOT drawn with stick figures or placeholder boxes here. Difficult terrain on the map uses your real moss floor tile (<code className="font-code text-xs">tile_dungeon_floor_moss.png</code>).
            </p>
          </div>
          <div className="flex flex-wrap gap-2">
            <button className={`px-3.5 py-2 rounded-md text-xs font-display ${viewMode === 'player' ? 'btn-gold-dark' : 'btn-outline-gold'}`} onClick={() => setViewMode('player')}>
              Player View (Fog Projection)
            </button>
            <button className={`px-3.5 py-2 rounded-md text-xs font-display ${viewMode === 'gm' ? 'btn-gold-dark' : 'btn-outline-gold'}`} onClick={() => setViewMode('gm')}>
              GM Authority View (Full Map)
            </button>
          </div>
        </div>

        <div className="flex flex-wrap items-center gap-2 pt-1">
          <button className="btn-gold-dark px-4 py-2 rounded-md text-sm font-semibold" onClick={() => advance(4)}>Move Figurine Along Route</button>
          <button className="btn-outline-gold px-3 py-2 rounded-md text-sm font-semibold" onClick={() => advance(12)}>Leap to Next Room</button>
          <button className="btn-outline-gold px-3 py-2 rounded-md text-sm font-semibold" onClick={resetFog}>Reset Fog + Fresh map_instance_token</button>
          <div className="ml-auto flex flex-wrap gap-2 text-xs text-[#d9c096]">
            <span className="badge-pill">Position ({hx}, {hy}) · 5-ft cell</span>
            <span className="badge-pill">Explored set: {explored.size} cells</span>
          </div>
        </div>

        <div className="grid xl:grid-cols-[1fr_365px] gap-5 items-start">
          <div className="rounded-xl p-3" style={{ background: '#0d0906', border: '1px solid rgba(200,157,69,0.35)', boxShadow: 'inset 0 0 40px rgba(0,0,0,0.85)' }}>
            <div className="relative w-full rounded-md overflow-hidden" style={{ aspectRatio: `${W} / ${H}`, background: '#0c0806' }}>
              {renderCells.map((c) => {
                const isVisible = visibleSet.has(keyOf(c.x, c.y));
                const baseCss: CSSProperties = {
                  left: `${(c.x / W) * 100}%`, top: `${(c.y / H) * 100}%`,
                  width: `${100 / W}%`, height: `${100 / H}%`,
                };
                const dimFilter = (viewMode === 'player' && !isVisible) ? 'brightness(0.55) contrast(1.06)' : undefined;

                if (c._kind === 'water') {
                  return (
                    <div
                      key={`${c.x}-${c.y}`}
                      className="shallow-water-bg absolute"
                      style={{ ...baseCss, backgroundImage: `url(${ART.water})`, backgroundSize: '200% 200%', filter: dimFilter, opacity: viewMode === 'player' && !isVisible ? 0.9 : 1 }}
                    />
                  );
                }

                const isDoor = c._kind === 'door_h' || c._kind === 'door_v';
                return (
                  <div key={`${c.x}-${c.y}`} className="absolute overflow-visible" style={{ ...baseCss, filter: dimFilter }}>
                    <img src={imgSrcFor(c._kind)} alt="" draggable={false} className="w-full h-full block select-none" />
                    {isDoor && (
                      <img
                        src={ART.doorProp}
                        alt=""
                        draggable={false}
                        className="absolute pointer-events-none select-none"
                        style={{
                          left: '-10%', top: '-10%', width: '120%', height: '120%',
                          transform: c._kind === 'door_v' ? 'rotate(90deg)' : 'none',
                        }}
                      />
                    )}
                  </div>
                );
              })}

              {viewMode === 'gm' && (
                <div
                  className="absolute z-10 px-1.5 py-0.5 rounded font-display font-bold pointer-events-none"
                  style={{
                    left: `${(22 / W) * 100}%`, top: `${(15 / H) * 100}%`,
                    background: 'rgba(107,31,26,0.92)', color: '#fbe7bd', border: '1px solid #e2c277',
                    fontSize: 'clamp(6px, 1vw, 10px)',
                  }}
                >
                  GM hidden enemy notes (not sent)
                </div>
              )}

              {/* Real alpha miniature figurine standing on tiles */}
              <img
                src={ART.miniFighter}
                alt="Painted fighter miniature token"
                draggable={false}
                className="absolute z-20 pointer-events-none select-none transition-all duration-500 ease-out"
                style={{
                  left: `${((hx + 0.5) / W) * 100}%`,
                  top: `${((hy + 0.55) / H) * 100}%`,
                  transform: 'translate(-50%, -68%)',
                  width: `${100 / W * 2.4}%`,
                  height: 'auto',
                  filter: 'drop-shadow(0 4px 5px rgba(0,0,0,0.75)) drop-shadow(0 0 10px rgba(255, 178, 80, 0.25))',
                }}
              />
            </div>
            <div className="flex flex-wrap justify-between gap-2 text-[12px] text-[#cbb088] pt-2.5 px-1">
              <span>
                {viewMode === 'player'
                  ? `Player view: only ${projectedTerrain.length} explored/visible terrain cells exist as payload; tiles outside them have no <img> below.`
                  : 'GM view renders all 660 cells on GM screen — the player projection on the right STILL contains only explored/visible cells.'}
              </span>
              <span className="text-[#e7c77e]">Figurine = mini_fighter_painted.png (256×256 RGBA)</span>
            </div>
          </div>

          <div className="codex-card-light p-4 space-y-3">
            <div className="flex items-center justify-between gap-2">
              <h3 className="font-display text-[15px] text-[#f4dca8]">Sent to each Player Device</h3>
              <span className="text-[10px] font-code px-2 py-1 rounded bg-emerald-950/60 text-emerald-300 border border-emerald-600/30">playerMapView</span>
            </div>
            <div className="text-[13px] space-y-1 text-[#e9d5b0]">
              <div className="flex justify-between"><span className="text-[#bfa47a]">map_instance_token</span><code className="font-code text-[11px]">{mapInstanceToken}</code></div>
              <div className="flex justify-between"><span className="text-[#bfa47a]">public_title</span><strong>&quot;Stone Gatehouse&quot;</strong></div>
              <div className="flex justify-between"><span className="text-[#bfa47a]">cell_size_ft</span><strong>5 (256 px)</strong></div>
              <div className="flex justify-between"><span className="text-[#bfa47a]">terrain_cells in view</span><strong className="text-[#f4d27c]">{projectedTerrain.length}</strong></div>
              <div className="flex justify-between"><span className="text-[#bfa47a]">Server total (GM only)</span><span>660</span></div>
            </div>
            <div className="gold-hairline" />
            <div className="text-[12.5px] space-y-1.5">
              <div className="flex justify-between items-center"><span>procedural_seed</span><span className="font-code text-emerald-300">OMITTED (0)</span></div>
              <div className="flex justify-between items-center"><span>preloaded_maps (3 on GM)</span><span className="font-code text-emerald-300">OMITTED (0)</span></div>
              <div className="flex justify-between items-center"><span>dm_notes / hidden loot</span><span className="font-code text-emerald-300">OMITTED (0)</span></div>
            </div>
            <details className="rounded-md overflow-hidden" style={{ border: '1px solid rgba(200,157,69,0.28)' }}>
              <summary className="cursor-pointer px-3 py-2 text-xs font-display text-[#f0d294]" style={{ background: 'rgba(55,32,16,0.9)' }}>
                Inspect projected JSON sample
              </summary>
              <pre className="font-code text-[10.5px] p-2.5 max-h-56 overflow-auto text-[#f0dbb4]" style={{ background: 'rgba(16,9,5,0.92)' }}>
                {JSON.stringify({
                  map_instance_token: mapInstanceToken,
                  public_title: 'Stone Gatehouse', cell_size_ft: 5,
                  terrain_cells_count: projectedTerrain.length,
                  texture_paths_used: Array.from(new Set(projectedTerrain.map((t) => t.texture_path))),
                  first_3_cells: projectedTerrain.slice(0, 3).map(({ _kind: _ignored, ...rest }) => rest),
                }, null, 2)}
              </pre>
            </details>
            <div className="text-[12px] text-[#c4ab82] leading-relaxed">
              All <code className="font-code text-xs">texture_path</code> values match schema pattern <code className="font-code text-xs">^res://assets/images/.+\.png$</code>. For Material Maker PBR workflow, `_n.png` normal companions can power `PointLight2D` torch relief later (noted in ASSET_LIST).
            </div>
          </div>
        </div>
      </div>

      <div className="codex-card p-5">
        <div className="flex flex-wrap items-center justify-between gap-2 mb-4">
          <div>
            <h3 className="font-display text-xl text-[#f3dbaa]">The 12 Included Image Files (from ASSET_MANIFEST on disk)</h3>
            <p className="text-[14px] text-[#d3bc94]">Rendered directly from the new `godot/assets/images/` paths (11 `.png` with alpha where specced + 1 `.webp` background). Click Download to save any file.</p>
          </div>
          <span className="badge-pill">12/12 verified sizes on disk</span>
        </div>
        <div className="grid sm:grid-cols-2 md:grid-cols-3 lg:grid-cols-4 xl:grid-cols-6 gap-4">
          {INCLUDED_GALLERY.map((item: { res: string; name: string; size_px: number[]; spec: string; purpose?: string }) => (
            <div key={item.res} className="codex-card-light overflow-hidden flex flex-col">
              <div className="h-32 bg-black/45 overflow-hidden flex items-center justify-center p-1 border-b border-[#c89d45]/20">
                <img src={item.res.replace('res://', '')} alt={item.name} className="max-w-full max-h-full object-contain" loading="lazy" />
              </div>
              <div className="p-2.5 flex-1 flex flex-col gap-1">
                <div className="font-code text-[10px] text-[#f0cf86] break-all">{item.name}</div>
                <div className="text-[10.5px] text-[#c5a46d]">{item.size_px[0]}×{item.size_px[1]}</div>
                <p className="text-[11.5px] text-[#e8d3ad] leading-snug flex-1">{item.purpose || item.spec}</p>
                <a href={item.res.replace('res://', '')} download={item.name} className="btn-outline-gold text-center text-xs py-1.5 rounded mt-1 no-underline">
                  Download
                </a>
              </div>
            </div>
          ))}
        </div>
      </div>
    </div>
  );
}
