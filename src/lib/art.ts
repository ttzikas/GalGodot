// Relative URLs to external image files in public/assets/images/ — exact mirror of godot/assets/images/
// matching ASSET_LIST.md paths (ui/, maps/dungeon/, tokens/).

export const ART = {
  bgWebp: 'assets/images/ui/ui_bg_main_menu.webp',
  parchment: 'assets/images/ui/ui_panel_parchment.png',
  frameGold: 'assets/images/ui/ui_frame_gold_ornate.png',
  btnOxblood: 'assets/images/ui/ui_btn_oxblood_normal.png',
  btnIron: 'assets/images/ui/ui_btn_iron_normal.png',
  iconD20: 'assets/images/ui/ui_icon_d20_gold.png',
  // Dungeon map textures & props (maps/dungeon/)
  floor: 'assets/images/maps/dungeon/tile_dungeon_floor_stone.png',
  moss: 'assets/images/maps/dungeon/tile_dungeon_floor_moss.png',
  wall: 'assets/images/maps/dungeon/tile_dungeon_wall_masonry.png',
  water: 'assets/images/maps/dungeon/tile_dungeon_water_shallow.png',
  doorProp: 'assets/images/maps/dungeon/prop_door_iron_wood.png',
  // Miniatures & portraits (tokens/)
  miniFighter: 'assets/images/tokens/mini_fighter_painted.png',
} as const;

// Zip-relative paths inside Godot project (assets/images/...) for the 12 included real files on disk.
export const INCLUDED_IMAGE_ZIP_PATHS = [
  'assets/images/ui/ui_bg_main_menu.webp',
  'assets/images/ui/ui_panel_parchment.png',
  'assets/images/ui/ui_frame_gold_ornate.png',
  'assets/images/ui/ui_btn_oxblood_normal.png',
  'assets/images/ui/ui_btn_iron_normal.png',
  'assets/images/ui/ui_icon_d20_gold.png',
  'assets/images/maps/dungeon/tile_dungeon_floor_stone.png',
  'assets/images/maps/dungeon/tile_dungeon_floor_moss.png',
  'assets/images/maps/dungeon/tile_dungeon_wall_masonry.png',
  'assets/images/maps/dungeon/tile_dungeon_water_shallow.png',
  'assets/images/maps/dungeon/prop_door_iron_wood.png',
  'assets/images/tokens/mini_fighter_painted.png',
] as const;

export const FONT_FILES = [
  { family: 'Cinzel', file: 'Cinzel.ttf', descriptor: { weight: '400 900', style: 'normal' } },
  { family: 'EBGaramond', file: 'EBGaramond.ttf', descriptor: { weight: '400 800', style: 'normal' } },
  { family: 'EBGaramond', file: 'EBGaramond-Italic.ttf', descriptor: { weight: '400 700', style: 'italic' } },
] as const;
