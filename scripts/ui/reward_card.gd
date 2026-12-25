class_name RewardCard
extends Control
## Painted card for relics, potions and rewards. Fully custom-drawn, click to pick.

signal picked(index: int)

var index := 0
var badge_text := "RELIC"
var title := ""
var desc := ""
var icon_kind := "flame"
var rarity := "common"
var price := -1
var selected := false
var hovered := false
var disabled := false
var footer_text := ""
var _accent := GrimUI.C_GOLD
var _press := 0.0
var _time := 0.0


func configure(data: Dictionary, p_index: int, p_price: int = -1, p_badge: String = "", p_disabled: bool = false) -> RewardCard:
	index = p_index
	title = String(data.get("title", data.get("name", "Relic")))
	desc = String(data.get("desc", ""))
	icon_kind = String(data.get("icon", "flame"))
	rarity = String(data.get("rarity", "common"))
	price = p_price
	disabled = p_disabled
	if p_badge != "":
		badge_text = p_badge
	elif price >= 0:
		badge_text = "PURCHASE"
	return self


func _ready() -> void:
	custom_minimum_size = Vector2(310, 420)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = Control.FOCUS_ALL
	_accent = GameData.RARITY_COLORS.get(rarity, GrimUI.C_GOLD)
	mouse_entered.connect(func():
		if not disabled:
			hovered = true
			mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
			Audio.hover()
		queue_redraw()
	)
	mouse_exited.connect(func():
		hovered = false
		queue_redraw()
	)
	focus_entered.connect(func():
		hovered = true
		queue_redraw()
	)
	focus_exited.connect(func():
		hovered = false
		queue_redraw()
	)
	resized.connect(queue_redraw)


func set_selected(v: bool) -> void:
	if selected == v:
		return
	selected = v
	var tw := create_tween()
	tw.tween_property(self, "scale", Vector2(1.035, 1.035) if v else Vector2.ONE, 0.14).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	z_index = 2 if v else 0
	queue_redraw()


func set_disabled(v: bool) -> void:
	disabled = v
	mouse_default_cursor_shape = Control.CURSOR_ARROW if v else Control.CURSOR_POINTING_HAND
	queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		accept_event()
		_try_pick()
	elif event is InputEventKey and event.pressed and (event.keycode == KEY_ENTER or event.keycode == KEY_SPACE):
		accept_event()
		_try_pick()


func _try_pick() -> void:
	if disabled:
		Audio.sfx("error", -10.0)
		return
	_press = 1.0
	picked.emit(index)


func _process(delta: float) -> void:
	_time += delta
	if _press > 0.0:
		_press = maxf(0.0, _press - delta * 5.0)
		queue_redraw()
	if selected or hovered or (not disabled and not selected):
		queue_redraw()


func _draw() -> void:
	var w := size.x
	var h := size.y
	var live := (hovered or selected) and not disabled
	var alpha := 0.55 if disabled else 1.0
	var accent := _accent if not disabled else Color(0.45, 0.42, 0.38)
	var pulse := 0.5 + 0.5 * sin(_time * 3.0)

	# Panel body
	var border_c := accent.lerp(GrimUI.C_GOLD_BRIGHT, 0.25) if live else accent
	border_c.a = (0.95 if live else 0.6) * alpha
	var body := GrimUI.make_style(
		Color(0.082, 0.066, 0.096, 0.98 * alpha) if live else Color(0.058, 0.047, 0.068, 0.97 * alpha),
		border_c,
		2 if selected else 1, 5, 0, 0, true)
	body.shadow_size = 26 if selected else 16
	body.shadow_color = Color(accent.r * 0.4, accent.g * 0.35, accent.b * 0.25, 0.45 * alpha) if selected else Color(0, 0, 0, 0.45 * alpha)
	body.shadow_offset = Vector2(0, 7)
	draw_style_box(body, Rect2(Vector2.ZERO, size))

	var live_alpha := 1.0 if live else 0.6
	GrimUI.draw_corner_brackets(self, Rect2(Vector2.ZERO, size).grow(-4.0), GrimUI.with_alpha(accent if live else accent, 0.85 * live_alpha * alpha), 20.0, 2.0 if selected else 1.5)
	# Top glow bar
	draw_line(Vector2(26.0, 5.0), Vector2(w - 26.0, 5.0), GrimUI.with_alpha(accent, 0.75 * alpha), 2.0)
	GrimUI.draw_diamond(self, Vector2(w * 0.5, 5.0), 4.0, GrimUI.with_alpha(accent, 0.95 * alpha))

	# Badge
	var badge_font := GrimUI.font("eyebrow")
	draw_string(badge_font, Vector2(0.0, 34.0), badge_text, HORIZONTAL_ALIGNMENT_CENTER, w, 12, GrimUI.with_alpha(accent.lerp(GrimUI.C_PARCHMENT, 0.3), 0.95 * alpha))
	draw_line(Vector2(w * 0.5 - 34.0, 43.0), Vector2(w * 0.5 + 34.0, 43.0), GrimUI.with_alpha(accent, 0.35 * alpha), 1.0)

	# Medallion
	var r := clampf(h * 0.112, 36.0, 50.0)
	var icon_c := Vector2(w * 0.5, 56.0 + r)
	if selected:
		draw_circle(icon_c, r * (1.38 + 0.05 * pulse), Color(accent.r, accent.g, accent.b, 0.10 * alpha))
		draw_circle(icon_c, r * 1.28, Color(accent.r, accent.g, accent.b, 0.10 * alpha))
	draw_circle(icon_c, r * 1.16, Color(0, 0, 0, 0.35 * alpha))
	draw_circle(icon_c, r * 1.08, Color(0.038, 0.03, 0.048, alpha))
	draw_arc(icon_c, r * 1.08, 0.0, TAU, 48, GrimUI.with_alpha(accent, 0.85 * alpha), 2.0, true)
	draw_arc(icon_c, r * 0.95, 0.0, TAU, 40, GrimUI.with_alpha(accent, 0.28 * alpha), 1.0, true)
	var draw_col := accent.lerp(GrimUI.C_PARCHMENT, 0.45) if rarity != "common" else Color("#e6d4ad")
	GrimSigils.draw_icon(self, icon_c, r * 0.62, icon_kind, GrimUI.with_alpha(draw_col, alpha), Color(0.038, 0.03, 0.048, alpha), selected)
	for a in [0.0, PI * 0.5, PI, PI * 1.5]:
		var dp := icon_c + Vector2(cos(a), sin(a)) * r * 1.26
		GrimUI.draw_diamond(self, dp, 3.0, GrimUI.with_alpha(accent, 0.7 * alpha))

	# Title
	var title_font := GrimUI.font("heading")
	var title_size := 23 if h >= 380 else 20
	var title_y := icon_c.y + r + 42.0
	draw_string(title_font, Vector2(14.0, title_y), title, HORIZONTAL_ALIGNMENT_CENTER, w - 28.0, title_size, GrimUI.with_alpha(GrimUI.C_PARCHMENT.lerp(accent, 0.18), alpha))

	# Divider
	var div_y := title_y + 15.0
	if w > 110.0:
		GrimUI.draw_divider(self, Vector2(30.0, div_y), Vector2(w - 30.0, div_y), accent, 0.45 * alpha)

	# Description, vertically centered in remaining middle area
	var desc_top := div_y + 14.0
	var footer_reserve := 54.0
	var desc_w := w - 56.0
	var desc_font := GrimUI.font("body")
	var desc_size := 18 if h >= 380 else 16
	var text_size := desc_font.get_multiline_string_size(desc, HORIZONTAL_ALIGNMENT_CENTER, desc_w, desc_size)
	var avail_h := h - footer_reserve - desc_top
	var text_y := desc_top + maxf(0.0, (avail_h - text_size.y) * 0.5) + desc_font.get_ascent(desc_size)
	draw_multiline_string(desc_font, Vector2(28.0, text_y), desc, HORIZONTAL_ALIGNMENT_CENTER, desc_w, desc_size, -1, GrimUI.with_alpha(GrimUI.C_TEXT.lerp(GrimUI.C_PARCHMENT, 0.25), 0.96 * alpha))

	# Footer
	var foot_y := h - 26.0
	var foot_font := GrimUI.font("heading")
	if footer_text != "":
		draw_string(foot_font, Vector2(14.0, foot_y), footer_text, HORIZONTAL_ALIGNMENT_CENTER, w - 28.0, 15, GrimUI.with_alpha(GrimUI.C_MUTED, 0.95 * alpha))
	elif price >= 0:
		var price_txt := "%d gold" % price
		var tw := foot_font.get_string_size(price_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 18).x
		var total_w := 24.0 + 8.0 + tw
		var start_x := (w - total_w) * 0.5
		var can_afford := not disabled
		var pcol := Color("#f0c869") if can_afford else Color(0.65, 0.55, 0.48)
		# coin icon
		draw_circle(Vector2(start_x + 11.0, foot_y - 6.0), 10.0, Color(0.45, 0.32, 0.12, alpha))
		draw_circle(Vector2(start_x + 11.0, foot_y - 6.0), 8.0, GrimUI.with_alpha(pcol, alpha))
		GrimUI.draw_diamond(self, Vector2(start_x + 11.0, foot_y - 6.0), 3.6, Color(0.2, 0.13, 0.06, alpha))
		draw_string(foot_font, Vector2(start_x + 30.0, foot_y), price_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, GrimUI.with_alpha(pcol, alpha))
	else:
		var footer := "CLICK TO CLAIM" if not disabled else footer_text
		var col := GrimUI.C_GOLD_BRIGHT if live else GrimUI.with_alpha(GrimUI.C_GOLD, 0.6)
		draw_string(foot_font, Vector2(14.0, foot_y), footer, HORIZONTAL_ALIGNMENT_CENTER, w - 28.0, 14, GrimUI.with_alpha(col, alpha))

	# Selection seal
	if selected:
		var c := Vector2(w - 30.0, 30.0)
		draw_circle(c, 17.0, Color(0.04, 0.03, 0.045, 0.9))
		draw_circle(c, 14.5, accent)
		GrimSigils.draw_icon(self, c, 9.0, "check", Color("#1b120b"), Color("#1b120b"))
	elif hovered and not disabled:
		draw_arc(Vector2(w * 0.5, h * 0.5), minf(w, h) * 0.5, 0.0, TAU, 4, Color(1, 1, 1, 0.0), 1.0)

	# Soft flash when clicked
	if _press > 0.0:
		draw_rect(Rect2(Vector2.ZERO, size), Color(1.0, 0.9, 0.65, 0.10 * _press))
