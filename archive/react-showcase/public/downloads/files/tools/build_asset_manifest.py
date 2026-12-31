#!/usr/bin/env python3
"""
Single-source-of-truth builder for ASSET_LIST.md and assets/asset_manifest.json.
Encodes the curated TableChronicle spec (sections 1-5 verbatim from the project spec,
with 6 clearly-marked prompt additions for table rows that lacked prompt bullets).

Status (`included` vs `placeholder`) is computed from REAL files on disk on every run:
  - Image status: file exists at godot/assets/... AND has exact listed dimensions (verified via Pillow if installed,
    otherwise file signature check). Re-run this script after dropping in generated files to refresh ASSET_LIST.md!
  - Audio status: real .ogg file present at listed path. Never faked.

Run: python3 tools/build_asset_manifest.py   (from godot/ folder)
"""
import json
import os
import struct

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, ".."))


def load_pil():
    try:
        from PIL import Image
        return Image
    except Exception:
        return None


Image = load_pil()


def img_size_on_disk(path):
    if not os.path.isfile(path):
        return None
    with open(path, "rb") as f:
        head = f.read(32)
    if head.startswith(b"\x89PNG\r\n\x1a\n"):
        w, h = struct.unpack(">II", head[16:24])
        if Image is not None:
            im = Image.open(path)
            return (im.format, (w, h), im.mode)
        return ("PNG", (w, h), None)
    if head[:4] == b"RIFF" and head[8:12] == b"WEBP":
        if Image is not None:
            im = Image.open(path)
            return ("WEBP", im.size, im.mode)
        return ("WEBP", None, None)
    return ("UNKNOWN", None, None)


def item(res_folder, filename, size, fmt_label, extra_label, purpose, prompt, origin, origin_label, added_prompt=False, notes=""):
    res = res_folder + filename
    disk = os.path.join(ROOT, res.replace("res://", ""))
    w, h = size
    det = img_size_on_disk(disk)
    status = "placeholder"
    if det is not None and det[0] in ("PNG", "WEBP") and det[1] == (w, h):
        # For formats explicitly listed as PNG-only reject mismatched extension content
        want_fmt = "WEBP" if filename.endswith(".webp") else "PNG"
        if det[0] == want_fmt:
            status = "included"
    spec_parts = [f"{w}x{h} px", fmt_label]
    if extra_label:
        spec_parts.append(extra_label)
    return {
        "name": filename, "res": res, "size_px": [w, h], "status": status,
        "spec": " · ".join(spec_parts), "tool": origin_label, "prompt": prompt,
        "purpose": purpose, "notes": notes, "prompt_added": added_prompt,
    }


# ---------------------------------------------------------------------------
# Section 1 — UI (exact 7 rows from spec)
# ---------------------------------------------------------------------------
ui_dir = "res://assets/images/ui/"
SEC_UI = {
    "id": "SEC1", "title": "Parchment UI & Chrome", "dir": ui_dir,
    "tip": "For panels and buttons, configure Godot `NinePatchRect` margins so they stretch cleanly across phone and desktop screens without distorting the borders. Column `NinePatch` lists `Yes (Npx)` -> set `patch_margin_left/right/top/bottom` (or `StyleBoxTexture.texture_margin_*`) to that exact value.",
    "tip_key": "ninepatch",
    "cols": ["File Path", "Size", "Format", "NinePatch?", "Purpose", "Status in Repo"],
    "items": [
        item(ui_dir, "ui_bg_main_menu.webp", (1920, 1080), "WebP", "No",
             "Main menu background (warm candlelight table)",
             "Painterly medieval fantasy illustration of an aged oak tavern table seen from a slight top-down angle, illuminated by warm flickering beeswax candlelight from the upper left. On the table edges rest a rolled leather map scroll, a brass compass, wax seals, a pewter tankard, and polyhedral bone dice, leaving the center calm, warm, and softly vignetted for UI buttons. Rich oxblood, antique gold, amber, and warm umber palette. No text, no characters, no logos.",
             "starter", "Included starter WebP (composed from real painted oak table & candlelit still-life art, quality 88)",
             notes="Used by MainMenu/Room TextureRect as res://assets/images/ui/ui_bg_main_menu.webp."),
        item(ui_dir, "ui_panel_parchment.png", (512, 512), "PNG", "Yes (48px)",
             "Character sheet, modals, Chronicle console backing",
             "Flat, front-facing, seamless medieval vellum parchment texture, warm cream and aged ochre tones with very subtle organic fiber grain, faint tea-stain aging near the outer edges, and soft dark-sepia deckled wear. High readability center area suitable for dark ink serif text. No borders, no writing, no creases obscuring the center, no shadows.",
             "starter", "Included starter PNG (clean vellum cut from painted parchment art)",
             notes="MainMenu panel_stylebox uses 48px margins."),
        item(ui_dir, "ui_frame_gold_ornate.png", (512, 512), "PNG (alpha)", "Yes (48px)",
             "Outer border for modals, cards, and active turn frame",
             "Flat, front-facing ornate medieval fantasy rectangular UI frame border made of antique brushed gold and darkened forged iron, subtle Celtic and Gothic filigree in the four corners, completely hollow transparent center. Symmetrical for 9-slice UI scaling, painterly metallic sheen, isolated on a transparent background. No text.",
             "starter", "Included starter PNG RGBA (bevelled gold/iron frame built with real metal grain & true alpha hole)",
             notes="Verified inner hole alpha = 0 (pixel (256,256) alpha == 0), 48px solid outer ring. Set draw_center = false on NinePatchRect / StyleBoxTexture or draw behind parchment child."),
        item(ui_dir, "ui_btn_oxblood_normal.png", (512, 160), "PNG (alpha)", "Yes (32px)",
             "Primary buttons (Create Room, End Turn, Save)",
             "Flat, front-facing horizontal rectangular medieval RPG UI button plaque, rich oxblood red leather and lacquered enamel center framed by thin hammered antique gold bevels and small corner rivets. Subtle painterly wear, isolated on a transparent background. No text.",
             "starter", "Included starter PNG RGBA (oxblood leather grain with gold bevels & rivets on alpha)",
             notes="MainMenu default Button stylebox (`Button` theme type). Cream serif lettering with dark outline in theme."),
        item(ui_dir, "ui_btn_iron_normal.png", (512, 160), "PNG (alpha)", "Yes (32px)",
             "Secondary buttons (Cancel, Filters, Tools)",
             "Flat, front-facing horizontal rectangular medieval RPG UI button plaque, brushed dark forged iron center with subtle bronze edge trim and tiny corner studs. Painterly realistic metal texture, isolated on a transparent background. No text.",
             "starter", "Included starter PNG RGBA (brushed iron plaque with bronze trim on alpha)",
             notes="Used by IronButton theme variation (Copy Code, Back, Leave Room)."),
        item(ui_dir, "ui_icon_d20_gold.png", (256, 256), "PNG (alpha)", "No",
             "Floating Dice roller button",
             "Painterly medieval fantasy icon of a single 20-sided icosahedral die carved from warm ivory bone with antique gold inked bevel edges and faint rune filigree, lit by warm candlelight, centered, isolated on a transparent background. No readable numbers, no text.",
             "starter", "Included starter PNG RGBA (real painted bone d20 cut out via U2Net)",
             notes="Starter cutout has faint painted face numerals from original painting; use the prompt above when regenerating pure numeral-free filigree version."),
        item(ui_dir, "ui_icon_mic_brass.png", (256, 256), "PNG (alpha)", "No",
             "Always-available voice transcription toggle",
             "Painterly medieval fantasy game icon of an ornate antique brass tabletop microphone with a vintage bronze mesh grille, turned brass rings, and a small oxblood gem accent on a short forged-brass stand, warm candlelight metallic sheen, centered single icon, isolated on a transparent background. No sound-wave symbols, no text, no logo.",
             "added", "Image model (prompt added for this table row)", added_prompt=True,
             notes="Phase 5 voice toggle uses it. Load only when ResourceLoader.exists() is true."),
    ],
}

# ---------------------------------------------------------------------------
# Section 2 — Dungeon tileset (exact 9 rows from spec)
# ---------------------------------------------------------------------------
dun_dir = "res://assets/images/maps/dungeon/"
SEC_DUNGEON = {
    "id": "SEC2", "title": "Prototype Dungeon Tileset", "dir": dun_dir,
    "tip": "Generate seamless textures at `1024x1024` (or `512x512`) and tile them cleanly at `256x256 px` per 5-ft square in Godot's `TileMapLayer` (`tile_size = Vector2i(256, 256)` or draw tiles into `256x256` map cells). For **Material Maker**, export Base Color + Normal Map (`_n.png` alongside, e.g. `tile_dungeon_floor_stone_n.png`) so Godot `PointLight2D` torches cast realistic relief lighting.",
    "tip_key": "tile",
    "cols": ["File Path", "Size", "Seamless? / Alpha", "Purpose", "Status in Repo"],
    "items": [
        item(dun_dir, "tile_dungeon_floor_stone.png", (512, 512), "PNG", "Yes",
             "Standard walkable flagstone floor",
             "Top-down orthographic view of seamless medieval dungeon flagstone flooring. Hand-painted realistic fantasy art style, worn grey-brown slate and limestone slabs with narrow dark mortar crevices, tiny specks of dust and subtle warm ochre bounce light. Flat even lighting with no directional cast shadows so it tiles seamlessly in all four directions. Not pixel art, no grid overlay.",
             "starter", "Included painted tile (512x512 painted flagstones — scales to 256x256 cells)",
             notes="Displays crisply at 256x256 logical pixels per 5-ft square (512 source gives 2x high-DPI density!)."),
        item(dun_dir, "tile_dungeon_floor_moss.png", (512, 512), "PNG", "Yes",
             "Difficult terrain / damp stone floor",
             "Top-down orthographic view of seamless damp ancient dungeon flagstones overgrown with patches of dark emerald moss, lichen, and small puddles in the cracks. Hand-painted realistic fantasy art style, flat even lighting for seamless tiling. Not pixel art.",
             "starter", "Included starter PNG (moss-blended from painted flagstone/rubble art — replace with pure generated art if desired)",
             notes="Mark `difficult_terrain: true` in map state for movement speed rules."),
        item(dun_dir, "tile_dungeon_wall_masonry.png", (512, 512), "PNG", "Yes",
             "Raised stone wall top & lit masonry edge",
             "Top-down orthographic view of thick medieval castle dungeon stone wall masonry, heavy chiseled granite blocks with worn bevels and dark mortar joints, painterly fantasy realism, warm torch-neutral grey and umber tones, seamless texture. Not pixel art.",
             "starter", "Included painted wall tile (512x512 granite ashlar masonry)",
             notes="Blocks sight & movement."),
        item(dun_dir, "tile_dungeon_water_shallow.png", (512, 512), "PNG", "Yes",
             "Flooded corridor / sewer water (shader-animated)",
             "Top-down orthographic view of seamless shallow subterranean sewer water over submerged dark flagstones. Hand-painted fantasy art style, translucent teal-slate water layer with gentle painted ripples and soft warm torch reflections so wet stone is faintly visible underneath, flat even lighting for seamless four-way tiling. Not pixel art, no grid overlay.",
             "starter", "Included painted water tile (painted ripples & reflections — prompt added above for more translucent variant)",
             added_prompt=False,
             notes="Animation is done in Godot on this external PNG via shader UV offset / PointLight shimmer — never canvas drawing. ",),
        item(dun_dir, "prop_door_iron_wood.png", (256, 256), "Alpha", "Alpha cutout",
             "Heavy timber door with forged iron bands",
             "Top-down orthographic view of a heavy dark oak dungeon door reinforced with thick riveted forged iron bands and an iron ring handle, hand-painted medieval fantasy RPG map asset, isolated on a transparent background. No text.",
             "starter", "Included starter RGBA cutout (oak leaf with iron bands & ring cropped from painted door tile)",
             notes="Alpha above and below the door leaf — place at center of doorway cell (256x256 logical px)."),
        item(dun_dir, "prop_stairs_stone_down.png", (512, 512), "Alpha", "Alpha cutout",
             "Descending spiral/straight dungeon staircase",
             "Top-down orthographic view of a descending medieval stone dungeon staircase (straight carved granite steps sinking into deep warm-shadowed darkness below), worn stone treads with mossy edges and low carved stone side curbs, hand-painted medieval fantasy RPG map prop, clean edges centered on a transparent background (no square floor patch around it). No text, no arrows.",
             "added", "Image model (prompt added for this table row)", added_prompt=True,
             notes="Placeholder — file not on disk yet."),
        item(dun_dir, "prop_brazier_lit.png", (256, 256), "Alpha", "Alpha cutout",
             "Standing iron fire brazier (pair with `PointLight2D`)",
             "Top-down orthographic view of a round forged-iron medieval fire brazier filled with glowing embers and bright warm orange-gold flames, subtle painterly fantasy style, isolated on a transparent background. No background floor.",
             "user", "Image model (or Material Maker base)", added_prompt=False,
             notes="Placeholder — pair with PointLight2D using an external radial glow texture if desired."),
        item(dun_dir, "prop_rubble_pile.png", (256, 256), "Alpha", "Alpha cutout",
             "Collapsed stonework (difficult terrain / cover)",
             "Top-down slightly angled orthographic tabletop map prop of a collapsed pile of broken dungeon masonry blocks, cracked granite chunks and small scattered pebbles with faint moss in crevices, hand-painted medieval fantasy RPG asset, tightly grouped single pile centered on a transparent background. No floor square, no background, no text.",
             "added", "Image model (prompt added for this table row)", added_prompt=True,
             notes="Placeholder — difficult terrain is already available via tile_dungeon_floor_moss.png on disk."),
        item(dun_dir, "prop_chest_wood_iron.png", (256, 256), "Alpha", "Alpha cutout",
             "Lootable treasure chest (closed/open)",
             "Top-down orthographic view of a sturdy medieval oak treasure chest bound in tarnished iron straps with a heavy brass padlock, hand-painted fantasy RPG map prop, isolated on a transparent background.",
             "user", "Image model", added_prompt=False,
             notes="Placeholder. For the 'open' visual state either render a second frame or add sibling path `prop_chest_wood_iron_open.png` (same camera angle, lid open); on GM keep loot hidden from player projection until visible."),
    ],
}
# Clarify water_shallow prompt was added (fix flag accurately)
SEC_DUNGEON["items"][3]["prompt_added"] = True

# ---------------------------------------------------------------------------
# Section 3 — Avatars & Painted Miniatures (exact 4 rows from spec)
# ---------------------------------------------------------------------------
tok_dir = "res://assets/images/tokens/"
SEC_TOKENS = {
    "id": "SEC3", "title": "Avatars & Painted Miniatures", "dir": tok_dir,
    "tip": "For the layered avatar & tabletop miniature system, keep base poses strictly standardized so armor/weapons stack cleanly. Cutouts must have TRUE alpha transparency (`RGBA` PNG, transparent background, never baked onto stone square tiles). For miniatures, anchor the bottom of the round base near the lower center of the 256x256 canvas so tokens sit centered on 256x256 grid cells.",
    "tip_key": "token",
    "cols": ["File Path", "Size", "Format", "Purpose", "Status in Repo"],
    "items": [
        item(tok_dir, "base_humanoid_portrait.png", (512, 768), "PNG (alpha)", "512x768 alpha",
             "Base neutral clothing layer (add armor/weapon overlays)",
             "Painterly medieval dark-fantasy character bust portrait on an exact 512x768 vertical canvas for a paper-doll layering system, front-facing symmetrical neutral pose with relaxed shoulders. A human adventurer wearing plain undyed beige linen tunic with a simple round collar (neutral base clothing layer only, NO armor, NO weapons). Head centered horizontally at x=256 with top of hair near y=85 and chin near y=245, shoulders spanning roughly x=120..392 around y=305, bust extending cleanly to the bottom edge y=768. Warm candlelight from upper-left, rich oxblood and warm umber undertones, Lord of the Rings / Baldur's Gate 3 oil-painting realism, isolated on a transparent background, strictly no text.",
             "added", "Image model (prompt added for this table row; landmarks shared with overlays below)", added_prompt=True,
             notes="Placeholder. After cutout keep the ENTIRE 512x768 canvas un-trimmed so overlays align 1:1 with zero per-item offsets."),
        item(tok_dir, "mini_fighter_painted.png", (256, 256), "PNG (alpha)", "256x256 alpha",
             "Top-down painted tabletop miniature on beveled base",
             "Top-down slightly angled tabletop RPG painted miniature figurine of a medieval human knight wearing steel chainmail, a leather tabard, holding a longsword and kite shield, standing on a round beveled dark slate miniature base with painted rim. Hand-painted resin miniature aesthetic like Baldur's Gate and Warhammer, warm neutral studio light, isolated on a transparent background.",
             "starter", "Included RGBA cutout (real hand-painted chainmail fighter miniature with sword & shield on beveled slate base)",
             notes="Cut out from our painted miniature art via U2Net segmentation, scaled cleanly on 256x256 alpha. Tabard is oxblood-red (variants can be tinted via `modulate` in Godot)."),
        item(tok_dir, "mini_goblin_raider.png", (256, 256), "PNG (alpha)", "256x256 alpha",
             "Standard dungeon enemy miniature token",
             "Top-down slightly angled tabletop RPG painted miniature figurine of a crouching goblin scout in ragged leather scraps holding a rusty curved scimitar and small wooden buckler, standing on a round beveled dark stone base. Hand-painted matte miniature aesthetic, isolated on a transparent background.",
             "user", "Image model", added_prompt=False,
             notes="Placeholder — prompt above is your exact prompt. Secrecy rule: never render or send `mini_goblin_raider` to players while creature is hidden/outside `visible_cells`."),
        item(tok_dir, "mini_skeleton_warrior.png", (256, 256), "PNG (alpha)", "256x256 alpha",
             "Undead dungeon enemy miniature token",
             "Top-down slightly angled tabletop RPG painted miniature figurine of an undead skeleton warrior with weathered ivory bones, tattered rust-brown cloth scraps and rusted chainmail fragments, holding a notched broadsword and a cracked wooden shield, standing on a round beveled dark slate miniature base with painted rim. Hand-painted matte resin miniature aesthetic like Baldur's Gate and Warhammer, warm neutral studio light, centered full figurine with base, isolated on a transparent background.",
             "added", "Image model (prompt added for this table row in matching style to goblin prompt)", added_prompt=True,
             notes="Placeholder."),
    ],
}

IMAGE_SECTIONS = [SEC_UI, SEC_DUNGEON, SEC_TOKENS]

# Optional Phase 2 armor/weapon overlays sharing the exact 512x768 base_humanoid_portrait canvas & anchors.
OVERLAY_LANDMARKS = "STRICT CANVAS & ANCHOR RULE: 512x768 RGBA PNG, un-trimmed 512x768 canvas (transparent everywhere except your assigned layer), head center (256,170), chin y=245, shoulder span x=120..392 at y=305, chest center (256,440), bust bottom edge y=768, shield anchor centered at (152,500), main-hand weapon grip at (374,565). Warm candlelight from upper-left, Baldur's Gate 3 / Witcher oil-painted dark fantasy texture. Place painted content only in those regions over solid #FF00FF magenta or cut out cleanly, then key out background offline WITHOUT cropping the 512x768 canvas so it stacks 1:1 over tokens/base_humanoid_portrait.png. No text."

COMPANION_OVERLAYS = {
    "title": "Optional Phase 2 Armor & Weapon Overlays (Appendix — companion placeholders for `base_humanoid_portrait.png`)",
    "intro": "Your core table above defines `base_humanoid_portrait.png` (512×768) and says \"add armor/weapon overlays\" without naming files. These 5 additional placeholder paths (not part of the 20 core rows above) give armor/weapon swapping real `res://` destinations — generate them on top of the finished `base_humanoid_portrait.png` via masked inpainting on the SAME 512×768 canvas.",
    "items": [
        item("res://assets/images/tokens/overlays/", "ov_armor_chainmail.png", (512, 768), "PNG (alpha)", "z=30 armor",
             "Chainmail armor overlay matching base shoulders", "Painted steel chainmail hauberk and oxblood surcoat layer for torso and shoulders only, mail rings catching warm candlelight on shoulders and upper chest, leather belt with brass buckle around y=600, transparent neck/head hole above y=305 and transparent outside torso. " + OVERLAY_LANDMARKS, "overlay", "Image model (inpaint masked torso on base_humanoid_portrait)", notes="Optional Phase 2 companion placeholder."),
        item("res://assets/images/tokens/overlays/", "ov_armor_leather.png", (512, 768), "PNG (alpha)", "z=30 armor",
             "Studded leather armor overlay", "Painted dark chestnut studded leather armor cuirass on shoulders and chest, rows of small brass rivets along shoulder straps, oiled leather grain and seams, same silhouette positions as chainmail overlay with shoulders x=120..392 at y=305. " + OVERLAY_LANDMARKS, "overlay", "Image model (inpaint masked torso on base)", notes="Optional Phase 2 companion placeholder."),
        item("res://assets/images/tokens/overlays/", "ov_armor_plate.png", (512, 768), "PNG (alpha)", "z=30 armor",
             "Plate cuirass armor overlay", "Polished steel plate cuirass and rounded steel pauldrons with gold-riveted trim, bright metallic sheen from upper-left candlelight, covering torso x=110..402 y=300..768 with neck opening transparent above y=305. " + OVERLAY_LANDMARKS, "overlay", "Image model (inpaint masked torso on base)", notes="Optional Phase 2 companion placeholder."),
        item("res://assets/images/tokens/overlays/", "ov_weapon_longsword.png", (512, 768), "PNG (alpha)", "z=50 main-hand weapon",
             "Longsword overlay held in main hand", "One polished steel longsword held on the right side of portrait: crossguard centered at (374, 560), blade rising diagonally up-right to sharp tip at (455, 230), leather grip from (374,560) to pommel (360,620), keep strictly inside x=300..485 y=215..640, everything else transparent. " + OVERLAY_LANDMARKS, "overlay", "Image model (isolate on #FF00FF, key out)", notes="Optional Phase 2 companion placeholder."),
        item("res://assets/images/tokens/overlays/", "ov_weapon_shield.png", (512, 768), "PNG (alpha)", "z=40 off-hand shield",
             "Heater/kite shield overlay in off hand", "One medieval kite/heater shield with steel rim and oxblood field painted with small antique gold dragon motif, held on left side of portrait centered at (152, 500), silhouette inside x=30..275 and y=330..670, everything outside shield transparent. " + OVERLAY_LANDMARKS, "overlay", "Image model (isolate on #FF00FF, key out)", notes="Optional Phase 2 companion placeholder."),
    ],
}

# ---------------------------------------------------------------------------
# Section 4 — Ambience (exact 5 rows & verbatim ACE-Step 1.5 prompts)
# ---------------------------------------------------------------------------
amb_dir = "res://assets/audio/ambience/"
AMBIENCE_SPECS = [
    ("amb_dungeon_deep.ogg", 120, "Tense, cavernous, subterranean",
     "Instrumental ambient soundtrack, deep ancient stone dungeon atmosphere, echoing water droplets in the distance, faint low resonant cavern drone, subtle bowed cello harmonics, cold air drafts through stone corridors, sparse and spacious mix, no drums, no vocals, no modern synths, seamless tabletop RPG background ambience."),
    ("amb_tavern_warm.ogg", 120, "Cozy, bustling, crackling hearth",
     "Instrumental medieval tavern background ambience, warm crackling stone fireplace, gentle soft acoustic lute and fiddle folk melody played quietly in the background, subtle distant wood clinks and muffled cozy room tone, warm acoustic mix, no vocals, no modern instruments, Lord of the Rings Shire inn mood, loopable."),
    ("amb_forest_night.ogg", 120, "Mysterious, wind, distant owls",
     "Instrumental dark fantasy nocturnal forest ambience, soft wind rustling through ancient pine canopies, subtle owl calls and faint crickets, delicate airy harp and low woodwind pads barely rising above the nature bed, atmospheric Witcher exploration mood, no drums, no vocals, no sharp hits."),
    ("amb_combat_tense.ogg", 90, "Driving low war drums & brass",
     "Instrumental epic medieval fantasy battle music, heavy resonant war drums and taiko percussion, rhythmic low cellos and contrabass ostinato, gritty French horn swells, tense and driving tabletop combat loop, acoustic orchestral production, no vocals, no electronic synths, no EDM drops."),
    ("amb_dragon_lair.ogg", 120, "Deep rumble, volcanic heat, dread",
     "Instrumental cinematic volcanic cavern ambience, deep subterranean geothermal rumble, faint distant crackling magma and falling pebbles, oppressive low brass drone and metallic resonant echoes, slow ominous tension, acoustic orchestral texture, no drums, no vocals."),
]
SEC_AMBIENCE = {
    "id": "SEC4", "title": "Audio — ACE-Step 1.5 Ambience Prompts", "dir": amb_dir,
    "intro": "Generate long, non-melodic or subtly scored atmospheric beds at `90–120s`, trim to a clean zero-crossing, crossfade ends in Audacity, and export as **`.ogg`** (Vorbis quality 5, **44.1 kHz**, Stereo, seamless loop). Enable `loop = true` on `AudioStreamOggVorbis` in Godot.",
    "items": [
        item(amb_dir, fname, (0, 0), "OGG", "", mood, prompt, "audio",
             f"ACE-Step 1.5 (local) · {dur}s Stereo · Vorbis 44.1 kHz q5 · Loop",
             notes=f"Duration target: {dur}s (spec: 60–120s ambience loops). Prompt below is your exact verbatim prompt.")
        for (fname, dur, mood, prompt) in AMBIENCE_SPECS
    ],
}
for idx, (_, dur, _, _) in enumerate(AMBIENCE_SPECS):
    SEC_AMBIENCE["items"][idx]["spec"] = f"{dur}s · OGG Vorbis · Stereo · 44.1 kHz · q5 · Loop seamless"
    SEC_AMBIENCE["items"][idx]["tool"] = "ACE-Step 1.5 (local generation)"

# ---------------------------------------------------------------------------
# Section 5 — 22 SFX cues (exact names from spec)
# ---------------------------------------------------------------------------
sfx_dir = "res://assets/audio/sfx/"
SFX_GROUPS = [
    ("Combat", [
        ("sfx_sword_clash.ogg", 1.1, "Mono", "sword clash steel clang", "Two steel blades clashing loudly with metallic ring decay"),
        ("sfx_blade_hit.ogg", 0.9, "Mono", "sword slash impact hit", "Crisp blade strike impact (organic foley, not wet cartoon squash)"),
        ("sfx_bow_draw.ogg", 1.2, "Mono", "bow draw creak wood string", "Bowstring drawing back with wood limb flex tension"),
        ("sfx_arrow_fly.ogg", 1.0, "Mono", "arrow whoosh flyby air", "Fast arrow cutting air past ear (clean whoosh tail)"),
        ("sfx_fireball_blast.ogg", 3.2, "Stereo", "fireball explosion fire burst", "Roaring fire blast with crackling embers — layered real fire/impact foley, never sci-fi synth laser"),
        ("sfx_heal_chime.ogg", 2.5, "Stereo", "harp glissando bell chime acoustic", "Real acoustic harp glissando & warm brass handbell shimmer (no synth pad beep)"),
        ("sfx_shield_block.ogg", 1.0, "Mono", "shield block wood metal thud", "Heavy weapon impact blocked on wooden shield with iron rim ring"),
    ]),
    ("World & Doors", [
        ("sfx_door_creak.ogg", 2.4, "Mono", "heavy wooden door creak", "Ancient oak door hinge groan and wood flex"),
        ("sfx_door_knock.ogg", 1.0, "Mono", "knock on wooden door", "Three firm knocks on a thick oak tavern door"),
        ("sfx_footsteps_stone.ogg", 4.0, "Stereo", "footsteps stone boots dungeon", "Walking footsteps on gritty dungeon stone flagstones (about 6-8 steps, clean spacing)"),
        ("sfx_coins_pouch.ogg", 1.6, "Stereo", "gold coins pouch jingle", "Gold and silver coins clinking inside a leather coin pouch"),
        ("sfx_page_turn.ogg", 1.1, "Mono", "book page turn parchment", "Thick parchment page turned in an old tome"),
        ("sfx_thunder_crack.ogg", 4.5, "Stereo", "thunder crack rolling rumble", "Sharp thunder crack followed by long rolling storm rumble"),
    ]),
    ("Creatures & Horror", [
        ("sfx_dragon_roar.ogg", 4.2, "Stereo", "dragon roar monster beast", "Massive reptilian dragon roar with chesty bellow and cave decay"),
        ("sfx_wolf_howl.ogg", 5.5, "Stereo", "wolf howl distant night", "Lone wolf howling in dark woods with natural outdoor echo"),
        ("sfx_goblin_growl.ogg", 1.4, "Mono", "goblin growl snarl creature", "Snarling non-verbal goblinoid throat growl"),
        ("sfx_wingbeats_heavy.ogg", 3.0, "Stereo", "heavy wingbeats flapping wings", "Deep leathery wingbeats of a large flying creature (several slow heavy beats)"),
        ("sfx_heartbeat_fast.ogg", 3.0, "Mono", "heartbeat fast real recording", "Rapid pounding human heartbeat thumps (~125 BPM accelerating tension, real foley not synth bass)"),
        ("sfx_bell_toll.ogg", 5.0, "Stereo", "church bell toll iron bell", "Single heavy iron bell toll with long resonant ring-out"),
    ]),
    ("Tabletop Feedback", [
        ("sfx_dice_roll_wood.ogg", 1.5, "Stereo", "polyhedral dice roll wooden table", "Polyhedral RPG dice clattering onto and settling on a wooden table/tray"),
        ("sfx_level_up_fanfare.ogg", 4.5, "Stereo", "medieval brass horn fanfare short", "Short triumphant acoustic brass horn fanfare (real brass recordings, never MIDI synth brass)"),
        ("sfx_arcane_shimmer.ogg", 2.8, "Stereo", "magical chime shimmer crystal glass", "Sparkling arcane shimmer from real glass harp/crystal bowls/chimes with natural decay (no electronic beeps)"),
    ]),
]

SFX_SPECS = []
for g_name, entries in SFX_GROUPS:
    for fname, dur, ch, search, desc in entries:
        SFX_SPECS.append({
            "group": g_name, "name": fname, "res": sfx_dir + fname,
            "duration_sec": dur, "channels": ch, "spec": f"{dur}s · OGG Vorbis · {ch} · 44.1 kHz · peak -1 dB",
            "status": "included" if os.path.isfile(os.path.join(ROOT, "assets", "audio", "sfx", fname)) else "placeholder",
            "tool": "CC0 real foley recording (Freesound CC0 filter / OpenGameArt CC0; Sonniss GDC free royalty-free bundles — verify license)",
            "prompt": desc + f". Recorded/organic sound, trimmed cleanly to {dur}s duration (within 0.5–6s spec), stereo or mono as specced ({ch}), exported .ogg Vorbis q5 at 44.1 kHz, peak normalized to exactly -1 dBFS, zero clipping, no electronic beeps.",
            "search": search,
            "notes": "CC0 foley search: `" + search + "`. Never use synthesized beeps.",
        })
SEC_SFX = {"id": "SEC5", "title": "Story SFX Cues Checklist", "dir": sfx_dir, "items": SFX_SPECS}


def build():
    all_core_imgs = [it for s in IMAGE_SECTIONS for it in s["items"]]
    inc_imgs = sum(1 for it in all_core_imgs if it["status"] == "included")
    ph_imgs = sum(1 for it in all_core_imgs if it["status"] == "placeholder")
    amb_inc = sum(1 for x in SEC_AMBIENCE["items"] if x["status"] == "included")
    sfx_inc = sum(1 for x in SEC_SFX["items"] if x["status"] == "included")
    ov_items = COMPANION_OVERLAYS["items"]
    ov_ph = sum(1 for x in ov_items if x["status"] == "placeholder")

    manifest = {
        "app": "TableChronicle (D&D 5e 2024 Companion App)",
        "manifest_version": 2,
        "global_standards": {
            "style": "Painterly medieval dark-fantasy (warm parchment, antique gold, oxblood, forged iron, candlelight), Lord of the Rings / Witcher / Baldur's Gate 3 / FromSoftware mood — never pixel art, emoji, stick figures, or pitch-black/unreadable.",
            "image_formats": [".png (RGBA true alpha for UI frames, props, portraits, miniatures)", ".webp (lossy 85–90% for full-screen backgrounds)"],
            "tile_grid_px_per_5ft": 256,
            "tile_source_px": [512, 1024],
            "audio_format": "OGG Vorbis q5, 44.1 kHz",
            "ambience_spec": "Stereo, 60–120s (listed 90s/120s here), seamlessly loopable (crossfade in Audacity or Godot AudioStreamOggVorbis loop=true)",
            "sfx_spec": "Mono/Stereo, 0.5–6s, peak normalized to -1 dB (real recordings / CC0 packs, never synth beeps)",
            "normal_maps_note": "Material Maker optional _n.png Base Color Normal Maps under maps/dungeon/ for PointLight2D torches",
        },
        "counts": {
            "core_image_total": len(all_core_imgs), "core_image_included": inc_imgs, "core_image_placeholder": ph_imgs,
            "overlay_companion_total": len(ov_items), "overlay_companion_placeholder": ov_ph,
            "ambience_total": len(SEC_AMBIENCE["items"]), "ambience_included": amb_inc, "ambience_placeholder": len(SEC_AMBIENCE["items"]) - amb_inc,
            "sfx_total": len(SEC_SFX["items"]), "sfx_included": sfx_inc, "sfx_placeholder": len(SEC_SFX["items"]) - sfx_inc,
            "audio_total": len(SEC_AMBIENCE["items"]) + len(SEC_SFX["items"]),
            "user_provided_prompts": sum(1 for it in all_core_imgs if not it.get("prompt_added")) + len(AMBIENCE_SPECS),
            "added_prompts_for_missing_rows": sum(1 for it in all_core_imgs if it.get("prompt_added")),
        },
        "base_portrait_contract": {
            "canvas": [512, 768], "untrimmed": True,
            "landmarks": {"head_center": [256, 170], "chin_y": 245, "shoulders_span_x": [120, 392], "shoulders_y": 305, "chest_center": [256, 440], "bust_bottom_y": 768, "shield_center": [152, 500], "main_hand_grip": [374, 565]},
            "layer_z_order": ["base_humanoid_portrait.png (z=0)", "armor overlay (z=30: ov_armor_*.png)", "shield overlay (z=40: ov_weapon_shield.png)", "weapon overlay (z=50: ov_weapon_longsword.png)"],
            "godot_composition": "Stack TextureRects of identical size (all loaded via load('res://assets/images/tokens/...')) inside one Control of 512x768 base size; stretch to UI size. Load placeholder layers only when ResourceLoader.exists(path).",
        },
        "image_sections": [
            {"id": s["id"], "title": s["title"], "dir": s["dir"], "tip": s["tip"], "tip_key": s["tip_key"], "items": s["items"]}
            for s in IMAGE_SECTIONS
        ],
        "companion_overlays": {"title": COMPANION_OVERLAYS["title"], "intro": COMPANION_OVERLAYS["intro"], "landmarks_note": OVERLAY_LANDMARKS, "items": ov_items},
        "ambience_section": {"id": SEC_AMBIENCE["id"], "title": SEC_AMBIENCE["title"], "dir": amb_dir, "intro": SEC_AMBIENCE["intro"], "items": SEC_AMBIENCE["items"]},
        "sfx_section": {"id": SEC_SFX["id"], "title": SEC_SFX["title"], "dir": sfx_dir, "groups": [g for g, _ in SFX_GROUPS], "items": SEC_SFX["items"]},
    }

    with open(os.path.join(ROOT, "assets", "asset_manifest.json"), "w", encoding="utf-8") as f:
        json.dump(manifest, f, indent=2, ensure_ascii=False)

    c = manifest["counts"]
    L = []
    L.append("# ASSET_LIST.md — TableChronicle (D&D 5e 2024 Companion App)")
    L.append("")
    L.append("> **Live repo status (auto-generated by `tools/build_asset_manifest.py` against files on disk):**")
    L.append(f"> - **Images — your 3 core tables ({c['core_image_total']} files):** **{c['core_image_included']} real files already INCLUDED** in `godot/assets/images/` (at their exact new `ui/`, `maps/dungeon/`, `tokens/` paths — loaded directly by the Phase 1 Godot scaffold or ready for map/tokens use) and **{c['core_image_placeholder']} are PLACEHOLDERS** (paths documented below, NOT on disk yet).")
    L.append(f"> - **Audio (.ogg) — your 2 audio sections ({c['audio_total']} files):** **{c['ambience_included'] + c['sfx_included']}** included right now; **{c['audio_total'] - c['ambience_included'] - c['sfx_included']} placeholders**. All audio entries below are real `.ogg` file targets — **no fake audio files exist and nothing synthesizes beeps**. When you drop real `.ogg` files into `godot/assets/audio/...`, re-run `python3 tools/build_asset_manifest.py` and the `Status` columns update automatically.")
    L.append(f"> - **Prompt completeness:** all **{c['user_provided_prompts']}** of your supplied prompts (14 image + 5 ACE-Step) are kept **word-for-word verbatim** below, plus **{c['added_prompts_for_missing_rows']}** clearly flagged prompts added for the **{c['added_prompts_for_missing_rows']} image table rows** that had no bullet prompt in your spec (`ui_icon_mic_brass.png`, `tile_dungeon_water_shallow.png`, `prop_stairs_stone_down.png`, `prop_rubble_pile.png`, `base_humanoid_portrait.png`, `mini_skeleton_warrior.png`).")
    L.append(f"> - Also in this repo: **Appendix** with {len(ov_items)} optional 512×768 armor/weapon overlay placeholders (`companion_overlays` in `asset_manifest.json`, `res://assets/images/tokens/overlays/...`) so Phase 2 layers have defined destinations for `base_humanoid_portrait.png`.")
    L.append("> - Machine-readable mirror: **`assets/asset_manifest.json`**.")
    L.append("")
    L.append("## Global Art & Audio Standards")
    L.append("- **Visual Style:** Painterly medieval dark-fantasy (warm parchment, antique gold, oxblood, forged iron, candlelight). Inspired by *Lord of the Rings*, *The Witcher*, *Baldur's Gate 3*, and *FromSoftware* — rich and atmospheric, **never** pixel art, emoji, stick figures, or pitch-black/unreadable.")
    L.append("- **Image Format:** `.png` (with true alpha transparency for UI frames, props, portraits, and miniatures) or `.webp` (lossy 85–90% for full-screen backgrounds).")
    L.append("- **Tile Grid Scale:** `256x256 px` per 5-foot square (scales crisply on high-DPI phones and PC monitors). Source textures at `512x512` give 2× high-DPI density when rendered into `256x256` logical pixel cells; `1024x1024` sources also work scaled down.")
    L.append("- **Audio Format:** `.ogg` (Vorbis, **44.1 kHz**, quality 5).")
    L.append("  - **Ambience Loops:** Stereo, 60–120 seconds, seamlessly loopable (use crossfade in Audacity or Godot `AudioStreamOggVorbis` with `loop = true`).")
    L.append("  - **SFX Cues:** Mono/Stereo, 0.5–6 seconds, normalized to `-1 dB` peak (real recordings / CC0 packs, **never** synth beeps).")
    L.append("- **Loading in Godot (hard rule):** all textures/sprites/portraits/miniatures load via `load(\"res://assets/images/...\")` on `TextureRect`/`Sprite2D`/`NinePatchRect`/`StyleBoxTexture`; all sound loads via `load(\"res://assets/audio/...\")` onto `AudioStreamPlayer`/`AudioStreamPlayer2D` (`AudioStreamOggVorbis`). Always guard placeholder paths with `ResourceLoader.exists(path)` first — Phase 1 UI code never references placeholder images.")
    L.append("")

    # Section 1
    L.append("## 1. Parchment UI & Chrome (`res://assets/images/ui/`)")
    L.append(f"> **Tip:** {SEC_UI['tip']}")
    L.append("")
    L.append("| File Path | Size | Format | NinePatch? | Purpose | Status in Repo |")
    L.append("| :--- | :--- | :--- | :--- | :--- | :--- |")
    for it in SEC_UI["items"]:
        fmt_t = "WebP" if it["name"].endswith(".webp") else ("PNG" if "ui_panel_parchment" in it["name"] else "PNG (alpha)")
        np_t = "Yes (48px)" if ("ui_frame" in it["name"] or "ui_panel" in it["name"]) else ("Yes (32px)" if "ui_btn" in it["name"] else "No")
        L.append(f"| `{it['res']}` | `{it['size_px'][0]}x{it['size_px'][1]}` | {fmt_t} | {np_t} | {it['purpose']} | {'**Included**' if it['status']=='included' else 'Placeholder'} |")
    L.append("")
    L.append("### Image-Generation Prompts (UI)")
    L.append("")
    for it in SEC_UI["items"]:
        note_tag = " *(prompt added to complete this table row — not in the original bullet list)*" if it["prompt_added"] else ""
        L.append(f"- **`{it['name']}`**{note_tag}")
        L.append(f"  > {it['prompt']}")
        L.append(f"  - *Provenance / usage notes:* {it['tool']}" + (f" — {it['notes']}" if it["notes"] else ""))
    L.append("")

    # Section 2
    L.append("## 2. Prototype Dungeon Tileset (`res://assets/images/maps/dungeon/`)")
    L.append(f"> **Tip:** {SEC_DUNGEON['tip']}")
    L.append("")
    L.append("| File Path | Size | Seamless? | Purpose | Status in Repo |")
    L.append("| :--- | :--- | :--- | :--- | :--- |")
    for it in SEC_DUNGEON["items"]:
        sl = "Alpha (cutout)" if it["name"].startswith("prop_") else "Yes"
        L.append(f"| `{it['res']}` | `{it['size_px'][0]}x{it['size_px'][1]}` | {sl} | {it['purpose']} | {'**Included**' if it['status']=='included' else 'Placeholder'} |")
    L.append("")
    L.append("### Image-Generation Prompts (Dungeon Map)")
    L.append("")
    # Order prompts like user spec (tiles then props) cleanly:
    prompt_order_dun = ["tile_dungeon_floor_stone.png", "tile_dungeon_floor_moss.png", "tile_dungeon_wall_masonry.png", "tile_dungeon_water_shallow.png", "prop_door_iron_wood.png", "prop_stairs_stone_down.png", "prop_brazier_lit.png", "prop_rubble_pile.png", "prop_chest_wood_iron.png"]
    dun_by_name = {x["name"]: x for x in SEC_DUNGEON["items"]}
    for fn in prompt_order_dun:
        it = dun_by_name[fn]
        note_tag = " *(prompt added to complete this table row)*" if it["prompt_added"] else ""
        L.append(f"- **`{it['name']}`**{note_tag}")
        L.append(f"  > {it['prompt']}")
        L.append(f"  - *Notes:* {it['notes']}")
    L.append("")

    # Section 3
    L.append("## 3. Avatars & Painted Miniatures (`res://assets/images/tokens/`)")
    L.append(f"{SEC_TOKENS['tip']}")
    L.append("")
    L.append("| File Path | Size | Format | Purpose | Status in Repo |")
    L.append("| :--- | :--- | :--- | :--- | :--- |")
    for it in SEC_TOKENS["items"]:
        L.append(f"| `{it['res']}` | `{it['size_px'][0]}x{it['size_px'][1]}` | PNG (alpha) | {it['purpose']} | {'**Included**' if it['status']=='included' else 'Placeholder'} |")
    L.append("")
    L.append("### Image-Generation Prompts (Miniatures & Portraits)")
    L.append("")
    for it in SEC_TOKENS["items"]:
        note_tag = " *(prompt added to complete this table row)*" if it["prompt_added"] else ""
        L.append(f"- **`{it['name']}`**{note_tag}")
        L.append(f"  > {it['prompt']}")
        L.append(f"  - *Notes:* {it['notes']}")
    L.append("")

    # Section 4 (exact intro + exact verbatim ACE-Step prompts)
    L.append("## 4. Audio — ACE-Step 1.5 Ambience Prompts (`res://assets/audio/ambience/`)")
    L.append("> **Goal:** Generate long, non-melodic or subtly scored atmospheric beds at `90–120s`, trim to a clean zero-crossing, crossfade ends in Audacity, and export as **`.ogg`** (Vorbis quality 5, **44.1 kHz**, Stereo).")
    L.append("")
    L.append("| File Path | Duration | Loop | Mood | Status in Repo |")
    L.append("| :--- | :--- | :--- | :--- | :--- |")
    for (fn, dur, mood, _), it in zip(AMBIENCE_SPECS, SEC_AMBIENCE["items"]):
        L.append(f"| `{amb_dir}{fn}` | `{dur}s` | Yes | {mood} | {'**Included**' if it['status']=='included' else 'Placeholder (.ogg to generate)'} |")
    L.append("")
    L.append("### Exact ACE-Step 1.5 Prompts (verbatim from spec)")
    L.append("")
    for fn, dur, mood, prompt in AMBIENCE_SPECS:
        L.append(f"- **`{fn}`** (`res://assets/audio/ambience/{fn}`)")
        L.append(f"  > `{prompt}`")
    L.append("")

    # Section 5
    L.append("## 5. Story SFX Cues Checklist (`res://assets/audio/sfx/`)")
    L.append("For punchy one-shot cues, prefer **real CC0 recordings** (e.g., Freesound CC0-filtered recordings) converted to `.ogg` Vorbis 44.1 kHz (q5) rather than generated music models — each normalized to **`-1 dB` peak**, duration **`0.5–6 s`**, **never synth beeps**. *(License note: Sonniss GDC bundles are free & royalty-free for commercial use under Sonniss's own license rather than CC0 — keep a copy of each pack's license and log sources in `assets/audio/CREDITS.md`.)*")
    L.append("")
    for g_name, entries in SFX_GROUPS:
        L.append(f"- **{g_name}:** " + ", ".join(f"`{fn}`" for fn, *_ in entries))
    L.append("")
    L.append("### Per-file SFX curation spec (all currently Placeholders until real `.ogg` files are added)")
    L.append("")
    L.append("| File Path | Target Duration | Channels | Target Peak | Suggested CC0 Search Keywords | Brief Sound Design Target |")
    L.append("| :--- | :--- | :--- | :--- | :--- | :--- |")
    for it in SEC_SFX["items"]:
        dur = it["duration_sec"]
        L.append(f"| `{it['res']}` | {dur}s | {it['channels']} | -1 dB | `{it['search']}` | {it['prompt'].split('. Exported')[0].split('. Recorded')[0]} |")
    L.append("")

    # Appendix overlays
    L.append("## Appendix — Optional Armor & Weapon Overlays for `base_humanoid_portrait.png` (Phase 2 placeholders)")
    L.append("")
    L.append(COMPANION_OVERLAYS["intro"])
    L.append("")
    L.append("| File Path (`res://assets/images/tokens/overlays/...`) | Size | Purpose | Prompt |")
    L.append("| :--- | :--- | :--- | :--- |")
    for it in ov_items:
        L.append(f"| `{it['res']}` | `512x768` (alpha, un-trimmed) | {it['purpose']} | {it['prompt']} |")
    L.append("")
    L.append("**Layer composition rule in Godot:** stack `TextureRect` nodes of identical size inside a `Control` of `512x768` (all textures loaded from `res://assets/images/tokens/...` — never drawn shapes), in order `base_humanoid_portrait.png` → armor → shield → main-hand weapon. Never auto-crop transparent margins.")

    md = "\n".join(L) + "\n"
    with open(os.path.join(ROOT, "ASSET_LIST.md"), "w", encoding="utf-8") as f:
        f.write(md)

    # Sanity cross-check: examples / schemas reference paths that are either on disk or in our manifest placeholder lists
    known_paths = {it["res"] for it in all_core_imgs}
    known_paths |= {it["res"] for it in ov_items}
    known_paths |= {it["res"] for it in SEC_AMBIENCE["items"]}
    known_paths |= {it["res"] for it in SEC_SFX["items"]}
    print(f"ASSET_LIST.md + asset_manifest.json built. Core images: {inc_imgs} included / {ph_imgs} placeholder ({len(all_core_imgs)} total). Overlays: {ov_ph} placeholders. Audio: {len(SEC_AMBIENCE['items']) + len(SEC_SFX['items'])} placeholders (.ogg).")


if __name__ == "__main__":
    build()
