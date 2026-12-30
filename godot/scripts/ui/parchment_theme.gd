extends RefCounted
## Phase 1 UI theme aligned with ASSET_LIST.md section 1 (res://assets/images/ui/).
## Every surface is an external image file from res://assets/images/ui/ (NinePatch/StyleBoxTexture
## using the manifest's specified patch margins) and fonts from res://assets/fonts/ (Cinzel + EB Garamond).
## Buttons use alpha PNG plaques (ui_btn_oxblood_normal / ui_btn_iron_normal), never drawn flat boxes.

const BG_MAIN_PATH := "res://assets/images/ui/ui_bg_main_menu.webp"
const PANEL_PATH := "res://assets/images/ui/ui_panel_parchment.png"
const FRAME_GOLD_PATH := "res://assets/images/ui/ui_frame_gold_ornate.png"
const BTN_OXBLOOD_PATH := "res://assets/images/ui/ui_btn_oxblood_normal.png"
const BTN_IRON_PATH := "res://assets/images/ui/ui_btn_iron_normal.png"
const FONT_DISPLAY_PATH := "res://assets/fonts/Cinzel.ttf"
const FONT_BODY_PATH := "res://assets/fonts/EBGaramond.ttf"
const FONT_ITALIC_PATH := "res://assets/fonts/EBGaramond-Italic.ttf"

const INK := Color("2b1b12")
const INK_MUTED := Color("5e422c")
const OXBLOOD := Color("6b1f1a")
const OXBLOOD_DEEP := Color("3f0f0b")
const ANTIQUE_GOLD := Color("c89d45")
const GOLD_BRIGHT := Color("ffe09c")
const CREAM := Color("f8ebd0")


static func load_font_or_null(path: String) -> Font:
    if ResourceLoader.exists(path):
        var res := load(path)
        if res is Font:
            return res
    return null


static func display_font(weight: float = 700.0) -> Font:
    var base := load_font_or_null(FONT_DISPLAY_PATH)
    if base == null:
        return ThemeDB.fallback_font
    var fv := FontVariation.new()
    fv.base_font = base
    fv.variation_opentype = {"wght": weight}
    return fv


static func body_font(weight: float = 460.0, italic: bool = false) -> Font:
    var base := load_font_or_null(FONT_ITALIC_PATH if italic else FONT_BODY_PATH)
    if base == null:
        return ThemeDB.fallback_font
    var fv := FontVariation.new()
    fv.base_font = base
    fv.variation_opentype = {"wght": weight}
    return fv


static func tex_box(tex_path: String, tex_margin: float, modulate: Color = Color.WHITE, pad_h: float = 26.0, pad_v: float = 14.0, expand_px: float = 0.0, draw_center: bool = true) -> StyleBoxTexture:
    var sb := StyleBoxTexture.new()
    if ResourceLoader.exists(tex_path):
        sb.texture = load(tex_path)
    sb.texture_margin_left = tex_margin
    sb.texture_margin_right = tex_margin
    sb.texture_margin_top = tex_margin
    sb.texture_margin_bottom = tex_margin
    sb.modulate_color = modulate
    sb.content_margin_left = pad_h
    sb.content_margin_right = pad_h
    sb.content_margin_top = pad_v
    sb.content_margin_bottom = pad_v
    sb.draw_center = draw_center
    if expand_px > 0.0:
        sb.expand_margin_left = expand_px
        sb.expand_margin_right = expand_px
        sb.expand_margin_top = expand_px
        sb.expand_margin_bottom = expand_px
    return sb


static func panel_stylebox() -> StyleBoxTexture:
    # ui_panel_parchment.png: 512x512, NinePatch margin 48px per ASSET_LIST.md
    return tex_box(PANEL_PATH, 48.0, Color(1, 1, 1, 1), 30.0, 26.0)


static func inner_panel_stylebox() -> StyleBoxTexture:
    return tex_box(PANEL_PATH, 48.0, Color(0.94, 0.90, 0.83, 1), 24.0, 16.0)


static func gold_frame_stylebox() -> StyleBoxTexture:
    # ui_frame_gold_ornate.png: 48px outer ring; center pixels are alpha=0 so inner panel draws cleanly over it.
    return tex_box(FRAME_GOLD_PATH, 48.0, Color(1, 1, 1, 1), 30.0, 30.0)


static func button_plaque_box(path: String, modulate: Color, expand_px: float = 0.0) -> StyleBoxTexture:
    # ui_btn_*_normal.png: 512x160, NinePatch margin 32px per ASSET_LIST.md
    return tex_box(path, 32.0, modulate, 26.0, 18.0, expand_px, path != FRAME_GOLD_PATH)


static func make_theme() -> Theme:
    var t := Theme.new()
    t.default_font = body_font(470.0)
    t.default_font_size = 30

    t.set_stylebox("panel", "PanelContainer", panel_stylebox())
    t.set_stylebox("panel", "Window", panel_stylebox())

    # Primary buttons: ui_btn_oxblood_normal.png (32px margins) + cream serif lettering
    t.set_stylebox("normal", "Button", button_plaque_box(BTN_OXBLOOD_PATH, Color(1, 1, 1, 1)))
    t.set_stylebox("hover", "Button", button_plaque_box(BTN_OXBLOOD_PATH, Color(1, 1, 1, 1)))
    t.set_stylebox("pressed", "Button", button_plaque_box(BTN_OXBLOOD_PATH, Color(0.74, 0.68, 0.68, 1)))
    t.set_stylebox("disabled", "Button", button_plaque_box(BTN_OXBLOOD_PATH, Color(0.55, 0.52, 0.5, 0.9)))
    # Focus halo uses external ui_frame_gold_ornate.png border (draw_center=false) around plaque
    t.set_stylebox("focus", "Button", tex_box(FRAME_GOLD_PATH, 48.0, Color(1, 1, 1, 1), 0, 0, 8.0, false))
    t.set_font("font", "Button", body_font(650.0))
    t.set_font_size("font_size", "Button", 26)
    t.set_color("font_color", "Button", CREAM)
    t.set_color("font_hover_color", "Button", GOLD_BRIGHT)
    t.set_color("font_pressed_color", "Button", Color("ffffff"))
    t.set_color("font_focus_color", "Button", GOLD_BRIGHT)
    t.set_color("font_disabled_color", "Button", Color("c8b79b"))
    t.set_color("font_outline_color", "Button", Color("220604"))
    t.set_constant("outline_size", "Button", 4)

    # PrimaryButton alias used by room.gd primary actions -> same oxblood plaque
    t.set_type_variation("PrimaryButton", "Button")
    for s in ["normal", "hover", "pressed", "disabled", "focus"]:
        t.set_stylebox(s, "PrimaryButton", t.get_stylebox(s, "Button"))

    # Secondary IronButton variation -> ui_btn_iron_normal.png (32px margins) + cream lettering
    t.set_type_variation("IronButton", "Button")
    t.set_stylebox("normal", "IronButton", button_plaque_box(BTN_IRON_PATH, Color(1, 1, 1, 1)))
    t.set_stylebox("hover", "IronButton", button_plaque_box(BTN_IRON_PATH, Color(1.0, 1.0, 0.96)))
    t.set_stylebox("pressed", "IronButton", button_plaque_box(BTN_IRON_PATH, Color(0.7, 0.7, 0.74, 1)))
    t.set_stylebox("disabled", "IronButton", button_plaque_box(BTN_IRON_PATH, Color(0.6, 0.6, 0.62, 0.9)))
    t.set_stylebox("focus", "IronButton", tex_box(FRAME_GOLD_PATH, 48.0, Color(1, 1, 1, 1), 0, 0, 8.0, false))
    t.set_font("font", "IronButton", body_font(650.0))
    t.set_font_size("font_size", "IronButton", 26)
    t.set_color("font_color", "IronButton", CREAM)
    t.set_color("font_hover_color", "IronButton", GOLD_BRIGHT)
    t.set_color("font_pressed_color", "IronButton", Color("ffffff"))
    t.set_color("font_focus_color", "IronButton", GOLD_BRIGHT)
    t.set_color("font_outline_color", "IronButton", Color("101216"))
    t.set_constant("outline_size", "IronButton", 4)

    # LineEdit inputs: light parchment backing so typed dark ink is crisp
    var le_normal := tex_box(PANEL_PATH, 48.0, Color(1, 1, 1, 1), 20.0, 12.0)
    var le_focus := tex_box(PANEL_PATH, 48.0, Color(1.0, 0.96, 0.84, 1), 20.0, 12.0)
    t.set_stylebox("normal", "LineEdit", le_normal)
    t.set_stylebox("focus", "LineEdit", le_focus)
    t.set_font("font", "LineEdit", body_font(540.0))
    t.set_font_size("font_size", "LineEdit", 30)
    t.set_color("font_color", "LineEdit", INK)
    t.set_color("font_placeholder_color", "LineEdit", Color("7b5d42"))
    t.set_color("caret_color", "LineEdit", OXBLOOD)

    t.set_font("font", "Label", body_font(470.0))
    t.set_font_size("font_size", "Label", 30)
    t.set_color("font_color", "Label", INK)
    return t


static func make_wood_background() -> TextureRect:
    # Main menu & room backdrop: ui_bg_main_menu.webp (1920x1080 external WebP from ASSET_LIST.md)
    var bg := TextureRect.new()
    bg.name = "MainMenuBackground"
    bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    if ResourceLoader.exists(BG_MAIN_PATH):
        bg.texture = load(BG_MAIN_PATH)
    bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
    bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
    bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
    return bg


static func make_menu_button(text: String) -> Button:
    var b := Button.new()
    b.text = text
    b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    b.custom_minimum_size = Vector2(0, 96) # ~48-52dp touch target
    b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
    return b


static func make_primary_button(text: String) -> Button:
    var b := make_menu_button(text)
    b.theme_type_variation = "PrimaryButton"
    return b


static func make_iron_button(text: String) -> Button:
    var b := make_menu_button(text)
    b.theme_type_variation = "IronButton"
    return b


static func style_label(lbl: Label, font_size: int, color: Color = INK, use_display: bool = false, align_center: bool = false, italic: bool = false) -> Label:
    lbl.add_theme_font_override("font", display_font(700) if use_display else body_font(480, italic))
    lbl.add_theme_font_size_override("font_size", font_size)
    lbl.add_theme_color_override("font_color", color)
    lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    if align_center:
        lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    return lbl
