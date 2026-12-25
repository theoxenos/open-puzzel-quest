class_name GrimUI
extends RefCounted
## Palette, fonts, style factories and custom-drawing helpers shared by all screens.

const C_INK := Color("#0b0a0d")
const C_PANEL := Color("#141117")
const C_PANEL_LIGHT := Color("#201a22")
const C_PARCHMENT := Color("#ecdfc7")
const C_TEXT := Color("#d9ccb7")
const C_MUTED := Color("#9c9082")
const C_GOLD := Color("#d8a84e")
const C_GOLD_BRIGHT := Color("#f5d48c")
const C_GOLD_DIM := Color("#8c6a32")
const C_CRIMSON := Color("#b23a34")
const C_BLOOD := Color("#7f1d22")
const C_GREEN := Color("#82c06a")
const C_TEAL := Color("#6fb7c4")
const C_STEEL := Color("#a9b6c4")
const C_PLAYER := Color("#e3a64b")
const C_PLAYER_DEEP := Color("#7c2d24")
const C_ENEMY := Color("#77d26d")
const C_ENEMY_DEEP := Color("#232128")
const C_SHADOW := Color(0, 0, 0, 0.55)

static var _font_cache: Dictionary = {}
static var _style_cache: Dictionary = {}


static func font(kind: String = "body") -> Font:
	var key := kind
	if _font_cache.has(key):
		return _font_cache[key]
	var result: Font
	match kind:
		"title":
			result = _variation("CinzelDecorative-Bold.ttf", 700, 1)
		"display":
			result = _variation("Cinzel.ttf", 800, 1)
		"heading":
			result = _variation("Cinzel.ttf", 700, 1)
		"label":
			result = _variation("Cinzel.ttf", 600, 0)
		"eyebrow":
			result = _variation("Cinzel.ttf", 700, 3)
		"eyebrow_wide":
			result = _variation("Cinzel.ttf", 600, 5)
		"body":
			result = _variation("CrimsonPro.ttf", 500, 0)
		"body_medium":
			result = _variation("CrimsonPro.ttf", 600, 0)
		"body_bold":
			result = _variation("CrimsonPro.ttf", 700, 0)
		"italic":
			result = _variation("CrimsonPro-Italic.ttf", 500, 0)
		"italic_bold":
			result = _variation("CrimsonPro-Italic.ttf", 700, 0)
		_:
			result = _variation("CrimsonPro.ttf", 500, 0)
	_font_cache[key] = result
	return result


static func _variation(file_name: String, weight: int, spacing: int) -> FontVariation:
	var fv := FontVariation.new()
	var path := "res://assets/fonts/" + file_name
	if ResourceLoader.exists(path):
		fv.base_font = load(path)
	else:
		var ff := FontFile.new()
		ff.load_dynamic_font(ProjectSettings.globalize_path(path))
		fv.base_font = ff
	var ts := TextServerManager.get_primary_interface()
	if ts:
		fv.variation_opentype = {ts.name_to_tag("wght"): weight}
	if spacing != 0:
		fv.spacing_glyph = spacing
	return fv


static func with_alpha(color: Color, alpha: float) -> Color:
	return Color(color.r, color.g, color.b, alpha)


static func label(text: String, size: int = 18, color: Color = C_TEXT, kind: String = "body", align: int = HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = align as HorizontalAlignment
	l.add_theme_font_override("font", font(kind))
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


static func wrapped_label(text: String, size: int = 18, color: Color = C_TEXT, kind: String = "body", align: int = HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	var l := label(text, size, color, kind, align)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return l


static func shadowed(l: Label, color: Color = Color(0, 0, 0, 0.7), offset: int = 2) -> Label:
	l.add_theme_color_override("font_shadow_color", color)
	l.add_theme_constant_override("shadow_offset_x", 0)
	l.add_theme_constant_override("shadow_offset_y", offset)
	l.add_theme_constant_override("shadow_outline_size", 1)
	return l


## Creates a StyleBoxFlat.
static func make_style(bg: Color, border: Color = Color.TRANSPARENT, border_w: int = 1, radius: int = 4, pad_h: int = 0, pad_v: int = 0, shadow: bool = false) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(border_w)
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = pad_h
	sb.content_margin_right = pad_h
	sb.content_margin_top = pad_v
	sb.content_margin_bottom = pad_v
	if shadow:
		sb.shadow_color = Color(0, 0, 0, 0.45)
		sb.shadow_size = 14
		sb.shadow_offset = Vector2(0, 5)
	return sb


static func draw_soft_panel(ci: CanvasItem, rect: Rect2, bg: Color = Color(0.07, 0.055, 0.08, 0.94), border: Color = Color(0.55, 0.42, 0.24, 0.7), radius: int = 5) -> void:
	var sb := make_style(bg, border, 1, radius, 0, 0, true)
	ci.draw_style_box(sb, rect)


## Ornate inset panel: dark fill, gold outline, inner hairline and corner brackets.
static func draw_ornate_panel(ci: CanvasItem, rect: Rect2, accent: Color = C_GOLD, bg: Color = Color(0.06, 0.05, 0.07, 0.93), inner_alpha: float = 0.35, corner: float = 16.0) -> void:
	var sb := make_style(bg, with_alpha(accent, 0.68), 1, 3, 0, 0, true)
	ci.draw_style_box(sb, rect)
	if rect.size.x < 28.0 or rect.size.y < 28.0:
		return
	var inner := rect.grow(-5.0)
	var hair := make_style(Color.TRANSPARENT, with_alpha(accent, inner_alpha), 1, 1)
	ci.draw_style_box(hair, inner)
	draw_corner_brackets(ci, inner.grow(1.0), accent, corner, 2.0)


static func draw_corner_brackets(ci: CanvasItem, rect: Rect2, color: Color, length: float = 14.0, width: float = 2.0) -> void:
	var c := color
	var o := 2.0
	var x0 := rect.position.x
	var y0 := rect.position.y
	var x1 := rect.end.x
	var y1 := rect.end.y
	var l := minf(length, minf(rect.size.x, rect.size.y) * 0.35)
	# Top-left
	ci.draw_line(Vector2(x0 + o, y0 + o + l), Vector2(x0 + o, y0 + o), c, width, true)
	ci.draw_line(Vector2(x0 + o, y0 + o), Vector2(x0 + o + l, y0 + o), c, width, true)
	# Top-right
	ci.draw_line(Vector2(x1 - o - l, y0 + o), Vector2(x1 - o, y0 + o), c, width, true)
	ci.draw_line(Vector2(x1 - o, y0 + o), Vector2(x1 - o, y0 + o + l), c, width, true)
	# Bottom-left
	ci.draw_line(Vector2(x0 + o, y1 - o - l), Vector2(x0 + o, y1 - o), c, width, true)
	ci.draw_line(Vector2(x0 + o, y1 - o), Vector2(x0 + o + l, y1 - o), c, width, true)
	# Bottom-right
	ci.draw_line(Vector2(x1 - o - l, y1 - o), Vector2(x1 - o, y1 - o), c, width, true)
	ci.draw_line(Vector2(x1 - o, y1 - o), Vector2(x1 - o, y1 - o - l), c, width, true)


static func draw_diamond(ci: CanvasItem, center: Vector2, r: float, color: Color) -> void:
	ci.draw_colored_polygon(PackedVector2Array([
		center + Vector2(0, -r), center + Vector2(r, 0),
		center + Vector2(0, r), center + Vector2(-r, 0),
	]), color)


## Horizontal ornamental divider with a central diamond.
static func draw_divider(ci: CanvasItem, from: Vector2, to: Vector2, color: Color = C_GOLD, alpha: float = 0.7) -> void:
	var mid := (from + to) * 0.5
	var c := with_alpha(color, alpha)
	ci.draw_line(from, Vector2(mid.x - 10.0, mid.y), c, 1.0, true)
	ci.draw_line(Vector2(mid.x + 10.0, mid.y), to, c, 1.0, true)
	draw_diamond(ci, mid, 4.0, c)
	draw_diamond(ci, Vector2(mid.x - 14.0, mid.y), 1.8, c)
	draw_diamond(ci, Vector2(mid.x + 14.0, mid.y), 1.8, c)


## Fills a rect with a vertical color gradient (top -> bottom) using per-vertex colors.
static func draw_vertical_gradient(ci: CanvasItem, rect: Rect2, top: Color, bottom: Color, _steps: int = 28) -> void:
	if rect.size.x <= 0.0 or rect.size.y <= 0.0:
		return
	var p0 := rect.position
	var p1 := Vector2(rect.end.x, rect.position.y)
	var p2 := rect.end
	var p3 := Vector2(rect.position.x, rect.end.y)
	ci.draw_polygon(PackedVector2Array([p0, p1, p2, p3]), PackedColorArray([top, top, bottom, bottom]))


## Fills a rect with a horizontal color gradient (left -> right) using per-vertex colors.
static func draw_horizontal_gradient(ci: CanvasItem, rect: Rect2, left: Color, right: Color, _steps: int = 28) -> void:
	if rect.size.x <= 0.0 or rect.size.y <= 0.0:
		return
	var p0 := rect.position
	var p1 := Vector2(rect.end.x, rect.position.y)
	var p2 := rect.end
	var p3 := Vector2(rect.position.x, rect.end.y)
	ci.draw_polygon(PackedVector2Array([p0, p1, p2, p3]), PackedColorArray([left, right, right, left]))


## Draws a texture cropped to cover the target area (object-fit: cover).
static func draw_cover(ci: CanvasItem, tex: Texture2D, target: Rect2, zoom: float = 1.0, focus: Vector2 = Vector2(0.5, 0.5)) -> void:
	if tex == null:
		return
	var ts := tex.get_size()
	if ts.x <= 0.0 or ts.y <= 0.0:
		return
	var scale := maxf(target.size.x / ts.x, target.size.y / ts.y) * zoom
	var draw_size := ts * scale
	var pos := target.position + (target.size - draw_size) * focus
	ci.draw_texture_rect(tex, Rect2(pos, draw_size), false)


## Draws a texture cropped to fit inside target, centered with nearest-neighbor-free scaling.
static func draw_fit(ci: CanvasItem, tex: Texture2D, target: Rect2, align_top: bool = true) -> void:
	if tex == null:
		return
	var ts := tex.get_size()
	if ts.x <= 0.0 or ts.y <= 0.0:
		return
	var scale := minf(target.size.x / ts.x, target.size.y / ts.y)
	var draw_size := ts * scale
	var pos := target.position + (target.size - draw_size) * 0.5
	if align_top:
		pos.y = target.position.y + (target.size.y - draw_size.y) * 0.3
	ci.draw_texture_rect(tex, Rect2(pos, draw_size), false)


static func load_tex(path: String) -> Texture2D:
	if ResourceLoader.exists(path):
		var t = load(path)
		if t is Texture2D:
			return t
	return null


## Applies the shared button look. Variants: primary, secondary, ghost, danger, card.
static func style_button(btn: Button, variant: String = "secondary", font_size: int = 17) -> void:
	var key := variant + "_" + str(font_size) + "_" + str(int(btn.get_meta("compact", false)))
	if not _style_cache.has(key):
		var normal: StyleBoxFlat
		var hover: StyleBoxFlat
		var pressed: StyleBoxFlat
		var disabled: StyleBoxFlat
		var focus: StyleBoxFlat
		var f_color := C_PARCHMENT
		var f_hover := Color.WHITE
		var f_pressed := C_GOLD_BRIGHT
		var f_disabled := Color(0.55, 0.5, 0.45, 0.6)
		var compact: bool = btn.get_meta("compact", false)
		var ph := 14 if compact else 22
		var pv := 6 if compact else 11
		match variant:
			"primary":
				normal = make_style(Color("#b7883f"), Color("#f3d48f"), 1, 3, ph, pv, true)
				hover = make_style(Color("#d8a84e"), Color("#fff0c4"), 2, 3, ph, pv, true)
				pressed = make_style(Color("#9b7030"), Color("#f3d48f"), 1, 3, ph, pv)
				disabled = make_style(Color("#3a322a"), Color("#5b4f3d"), 1, 3, ph, pv)
				focus = make_style(Color.TRANSPARENT, C_GOLD_BRIGHT, 2, 3, ph, pv)
				f_color = Color("#1a120b")
				f_hover = Color("#130d08")
				f_pressed = Color("#24170c")
			"danger":
				normal = make_style(Color("#2c1517"), Color("#8a3d33"), 1, 3, ph, pv)
				hover = make_style(Color("#431e20"), Color("#e0715e"), 2, 3, ph, pv)
				pressed = make_style(Color("#1e0e10"), Color("#c55a48"), 1, 3, ph, pv)
				disabled = make_style(Color("#1c1416"), Color("#3c2b2a"), 1, 3, ph, pv)
				focus = make_style(Color.TRANSPARENT, Color("#e0715e"), 2, 3, ph, pv)
				f_color = Color("#f0c9b8")
				f_hover = Color("#ffe6da")
				f_pressed = Color("#ffd2c0")
			"ghost":
				normal = make_style(Color(1, 1, 1, 0.0), Color(1, 1, 1, 0.0), 0, 3, ph, pv)
				hover = make_style(Color(1, 1, 1, 0.08), with_alpha(C_GOLD, 0.5), 1, 3, ph, pv)
				pressed = make_style(Color(1, 1, 1, 0.04), with_alpha(C_GOLD, 0.8), 1, 3, ph, pv)
				disabled = make_style(Color(1, 1, 1, 0.0), Color(1, 1, 1, 0.0), 0, 3, ph, pv)
				focus = make_style(Color.TRANSPARENT, C_GOLD, 2, 3, ph, pv)
				f_color = C_TEXT
				f_hover = C_GOLD_BRIGHT
				f_pressed = C_GOLD
			_:
				normal = make_style(Color(0.075, 0.062, 0.086, 0.94), with_alpha(C_GOLD, 0.55), 1, 3, ph, pv, true)
				hover = make_style(Color(0.15, 0.12, 0.15, 0.98), C_GOLD_BRIGHT, 2, 3, ph, pv, true)
				pressed = make_style(Color(0.05, 0.04, 0.06, 0.98), C_GOLD, 1, 3, ph, pv)
				disabled = make_style(Color(0.06, 0.055, 0.065, 0.75), Color(0.35, 0.3, 0.25, 0.45), 1, 3, ph, pv)
				focus = make_style(Color(0.1, 0.08, 0.1, 0.25), C_GOLD_BRIGHT, 2, 3, ph, pv)
				f_color = C_PARCHMENT
				f_hover = Color("#fff3dc")
				f_pressed = C_GOLD_BRIGHT
		_style_cache[key] = {
			"normal": normal, "hover": hover, "pressed": pressed, "disabled": disabled,
			"focus": focus, "font_color": f_color, "font_hover": f_hover,
			"font_pressed": f_pressed, "font_disabled": f_disabled,
			"font_focus": f_hover, "shadow": Color(0, 0, 0, 0.5),
		}
	var s: Dictionary = _style_cache[key]
	btn.add_theme_stylebox_override("normal", s.normal)
	btn.add_theme_stylebox_override("hover", s.hover)
	btn.add_theme_stylebox_override("pressed", s.pressed)
	btn.add_theme_stylebox_override("disabled", s.disabled)
	btn.add_theme_stylebox_override("focus", s.focus)
	btn.add_theme_font_override("font", font("heading"))
	btn.add_theme_font_size_override("font_size", font_size)
	btn.add_theme_color_override("font_color", s.font_color)
	btn.add_theme_color_override("font_hover_color", s.font_hover)
	btn.add_theme_color_override("font_pressed_color", s.font_pressed)
	btn.add_theme_color_override("font_disabled_color", s.font_disabled)
	btn.add_theme_color_override("font_focus_color", s.font_hover)
	btn.add_theme_color_override("font_hover_pressed_color", s.font_hover)
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	btn.focus_mode = Control.FOCUS_ALL
	if not btn.has_meta("sound_wired"):
		btn.set_meta("sound_wired", true)
		btn.pressed.connect(func(): Audio.click())
		btn.mouse_entered.connect(func():
			if not btn.disabled:
				Audio.hover()
		)


static func make_button(text: String, variant: String = "secondary", font_size: int = 17, compact: bool = false) -> Button:
	var b := Button.new()
	b.text = text
	b.set_meta("compact", compact)
	style_button(b, variant, font_size)
	return b


static func set_button_disabled_look(btn: Button, is_disabled: bool) -> void:
	btn.disabled = is_disabled
	btn.mouse_default_cursor_shape = Control.CURSOR_ARROW if is_disabled else Control.CURSOR_POINTING_HAND


## Formats e.g. 1234 -> "1,234".
static func num(n: int) -> String:
	var s := str(absi(n))
	var out := ""
	while s.length() > 3:
		out = "," + s.substr(s.length() - 3) + out
		s = s.substr(0, s.length() - 3)
	out = s + out
	return ("-" if n < 0 else "") + out


## Draws an HP / progress bar with an ornate frame.
static func draw_bar(ci: CanvasItem, rect: Rect2, ratio: float, fill: Color, bg: Color = Color(0.04, 0.035, 0.045, 0.9), border: Color = Color(0.55, 0.42, 0.24, 0.8), radius: int = 3) -> void:
	ci.draw_style_box(make_style(bg, border, 1, radius), rect)
	var clamped := clampf(ratio, 0.0, 1.0)
	if clamped <= 0.0:
		return
	var inner := rect.grow(-2.0)
	inner.size.x *= clamped
	# Keep corner radius from exceeding bar size.
	var r := mini(radius, int(maxf(1.0, inner.size.x * 0.5)))
	ci.draw_style_box(make_style(fill, Color(1, 1, 1, 0.0), 0, r), inner)
	# Glossy highlight strip.
	if inner.size.x > 6.0 and inner.size.y > 6.0:
		ci.draw_rect(Rect2(inner.position.x + 3.0, inner.position.y + 1.5, inner.size.x - 6.0, maxf(2.0, inner.size.y * 0.28)), Color(1, 1, 1, 0.14))
