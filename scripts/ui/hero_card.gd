class_name HeroCard
extends Control
## Large selectable hero card used on the hero-select screen.

signal chosen(hero_id: String)

var hero_id := "knight"
var hero_data: Dictionary
var selected := false
var hovered := false
var _bg: Panel
var _overlay: FrameOverlay
var _portrait: TextureRect
var _accent := GrimUI.C_GOLD
var _style_normal: StyleBoxFlat
var _style_hover: StyleBoxFlat
var _style_selected: StyleBoxFlat


class FrameOverlay:
	extends Control
	var card: HeroCard

	func _draw() -> void:
		if card == null:
			return
		var w := size.x
		var accent: Color = card._accent
		var strong := card.selected
		var live := card.selected or card.hovered
		# Portrait frame and bottom fade into the card body.
		var prect := Rect2(12.0, 12.0, w - 24.0, 250.0)
		var fade_h := 78.0
		GrimUI.draw_vertical_gradient(self, Rect2(prect.position.x, prect.end.y - fade_h, prect.size.x, fade_h), Color(0.062, 0.05, 0.072, 0.0), Color(0.062, 0.05, 0.072, 0.97), 18)
		var border_c := accent.lerp(GrimUI.C_GOLD_BRIGHT, 0.45) if live else GrimUI.with_alpha(accent, 0.55)
		draw_rect(prect, border_c, false, 2.0 if strong else 1.0)
		GrimUI.draw_corner_brackets(self, prect.grow(-4.0), GrimUI.with_alpha(GrimUI.C_GOLD_BRIGHT if live else accent, 0.95), 13.0, 2.0 if strong else 1.5)
		# Outer ornate frame
		GrimUI.draw_corner_brackets(self, Rect2(Vector2.ZERO, size).grow(-3.0), GrimUI.with_alpha(accent if not live else accent.lerp(GrimUI.C_GOLD_BRIGHT, 0.5), 0.9), 22.0, 2.0)
		# Top and bottom accent rules
		draw_line(Vector2(30.0, 5.0), Vector2(w - 30.0, 5.0), GrimUI.with_alpha(accent, 0.5 if not live else 0.9), 2.0)
		GrimUI.draw_diamond(self, Vector2(w * 0.5, 5.0), 4.0, accent if not live else GrimUI.C_GOLD_BRIGHT)
		if strong:
			# Chosen seal
			var c := Vector2(prect.end.x - 32.0, prect.position.y + 32.0)
			draw_circle(c, 20.0, Color(0.05, 0.04, 0.055, 0.85))
			draw_circle(c, 17.0, GrimUI.C_GOLD)
			draw_arc(c, 20.0, 0.0, TAU, 32, GrimUI.C_GOLD_BRIGHT, 2.0, true)
			GrimSigils.draw_icon(self, c, 11.0, "check", Color("#1c130c"), Color("#1c130c"))
		# Divider above abilities
		var y := 447.0
		GrimUI.draw_divider(self, Vector2(24.0, y), Vector2(w - 24.0, y), accent, 0.42 if not live else 0.7)
		# Bottom highlight line
		if strong:
			draw_line(Vector2(26.0, size.y - 5.0), Vector2(w - 26.0, size.y - 5.0), GrimUI.C_GOLD_BRIGHT, 2.0)


func _init(p_hero_id: String = "knight") -> void:
	hero_id = p_hero_id


func _ready() -> void:
	hero_data = GameData.HEROES[hero_id]
	_accent = hero_data.accent
	custom_minimum_size = Vector2(392, 628)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	focus_mode = Control.FOCUS_ALL
	resized.connect(func():
		pivot_offset = size * 0.5
		if _overlay != null:
			_overlay.queue_redraw()
	)
	_style_normal = GrimUI.make_style(Color(0.060, 0.049, 0.070, 0.965), GrimUI.with_alpha(_accent, 0.42), 1, 5, 0, 0, true)
	_style_hover = GrimUI.make_style(Color(0.076, 0.061, 0.086, 0.98), GrimUI.with_alpha(_accent.lerp(GrimUI.C_GOLD_BRIGHT, 0.4), 0.92), 1, 5, 0, 0, true)
	_style_hover.shadow_size = 20
	_style_selected = GrimUI.make_style(Color(0.086, 0.070, 0.096, 0.99), _accent.lerp(GrimUI.C_GOLD_BRIGHT, 0.5), 2, 5, 0, 0, true)
	_style_selected.shadow_size = 26
	_style_selected.shadow_color = Color(_accent.r * 0.55, _accent.g * 0.45, _accent.b * 0.3, 0.42)
	_style_normal.shadow_size = 14

	_bg = Panel.new()
	_bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_bg)

	# Portrait
	var frame := Control.new()
	frame.anchor_right = 1.0
	frame.offset_left = 12
	frame.offset_top = 12
	frame.offset_right = -12
	frame.offset_bottom = 262
	frame.clip_contents = true
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(frame)
	_portrait = TextureRect.new()
	_portrait.texture = GrimUI.load_tex(String(hero_data.portrait))
	_portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_portrait.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.add_child(_portrait)

	# Role eyebrow
	var role := GrimUI.label(String(hero_data.role).to_upper(), 12, _accent.lerp(GrimUI.C_GOLD_BRIGHT, 0.35), "eyebrow")
	_place(role, 22, 272, -22, 288)
	role.clip_text = true
	add_child(role)

	# Name
	var name_l := GrimUI.label(String(hero_data.name), 28, GrimUI.C_PARCHMENT, "heading")
	_place(name_l, 22, 285, -22, 322)
	name_l.clip_text = true
	GrimUI.shadowed(name_l, Color(0, 0, 0, 0.6), 2)
	add_child(name_l)

	# Epithet
	var epithet := GrimUI.label("%s  ·  %s" % [String(hero_data.epithet), String(hero_data.token_name)], 17, GrimUI.C_MUTED, "italic")
	_place(epithet, 22, 321, -22, 342)
	epithet.clip_text = true
	add_child(epithet)

	# Stat chips
	var stats := HBoxContainer.new()
	stats.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stats.add_theme_constant_override("separation", 14)
	_place(stats, 22, 346, -22, 376)
	add_child(stats)
	stats.add_child(_stat_chip("heart", "HP %d" % int(hero_data.max_hp), Color("#e07a6a")))
	stats.add_child(_stat_chip("sword", "OATH %d" % int(hero_data.oath_base), GrimUI.C_GOLD))
	stats.add_child(_stat_chip("aether", "AETHER %d" % int(hero_data.aether_start), Color("#7fc9e8")))

	# Passive
	var passive_row := HBoxContainer.new()
	passive_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	passive_row.add_theme_constant_override("separation", 10)
	_place(passive_row, 22, 386, -22, 442)
	add_child(passive_row)
	var pbadge := SigilBadge.new(String(hero_data.emblem), _accent, 34.0)
	pbadge.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	passive_row.add_child(pbadge)
	var pv := VBoxContainer.new()
	pv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pv.add_theme_constant_override("separation", 0)
	passive_row.add_child(pv)
	var pname := GrimUI.label("PASSIVE  ·  " + String(hero_data.passive_name).to_upper(), 12, _accent.lerp(GrimUI.C_GOLD_BRIGHT, 0.4), "eyebrow")
	pv.add_child(pname)
	var pdesc := GrimUI.wrapped_label(String(hero_data.passive_desc), 16, GrimUI.C_TEXT, "body_medium")
	pdesc.add_theme_constant_override("line_spacing", -2)
	pv.add_child(pdesc)

	# Abilities
	var abilities_v := VBoxContainer.new()
	abilities_v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	abilities_v.add_theme_constant_override("separation", 5)
	_place(abilities_v, 22, 455, -22, -10)
	abilities_v.alignment = BoxContainer.ALIGNMENT_BEGIN
	add_child(abilities_v)
	for ab_id in hero_data.abilities:
		abilities_v.add_child(_ability_row(ab_id))

	# Overlay frame (drawn on top, does not block input)
	_overlay = FrameOverlay.new()
	_overlay.card = self
	_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_overlay)

	mouse_entered.connect(_on_mouse_entered)
	mouse_exited.connect(_on_mouse_exited)
	focus_entered.connect(func(): _set_hover(true))
	focus_exited.connect(func(): _set_hover(false))
	_apply_styles()


func _place(c: Control, left: float, top: float, right: float, bottom: float) -> void:
	c.anchor_left = 0.0
	c.anchor_top = 0.0
	c.anchor_right = 1.0
	c.anchor_bottom = 0.0
	c.offset_left = left
	c.offset_top = top
	c.offset_right = right
	c.offset_bottom = bottom


func _stat_chip(icon: String, text: String, color: Color) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_theme_constant_override("separation", 5)
	var badge := SigilBadge.new(icon, color, 23.0, Color(0.07, 0.055, 0.075, 0.95), GrimUI.with_alpha(color, 0.65))
	badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(badge)
	var l := GrimUI.label(text, 14, color.lerp(GrimUI.C_PARCHMENT, 0.35), "label")
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(l)
	return h


func _ability_row(ab_id: String) -> HBoxContainer:
	var ab: Dictionary = GameData.ABILITIES[ab_id]
	var h := HBoxContainer.new()
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_theme_constant_override("separation", 10)
	h.custom_minimum_size = Vector2(0, 43)
	var badge := SigilBadge.new(String(ab.icon), _accent.lerp(GrimUI.C_PARCHMENT, 0.25), 30.0, Color(0.055, 0.043, 0.064, 0.95), GrimUI.with_alpha(_accent, 0.55))
	badge.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	h.add_child(badge)
	var v := VBoxContainer.new()
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", -1)
	h.add_child(v)
	var top := HBoxContainer.new()
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_theme_constant_override("separation", 8)
	v.add_child(top)
	top.add_child(GrimUI.label(String(ab.name), 16, GrimUI.C_GOLD_BRIGHT.lerp(GrimUI.C_PARCHMENT, 0.45), "label"))
	var cost := GrimUI.label("%d AETHER" % int(ab.cost), 11, Color("#8ecbe6"), "eyebrow")
	cost.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	top.add_child(cost)
	var desc := GrimUI.wrapped_label(String(ab.desc), 15, GrimUI.C_MUTED.lerp(GrimUI.C_TEXT, 0.45), "body")
	desc.add_theme_constant_override("line_spacing", -2)
	v.add_child(desc)
	return h


func _apply_styles() -> void:
	if _bg == null:
		return
	if selected:
		_bg.add_theme_stylebox_override("panel", _style_selected)
	elif hovered:
		_bg.add_theme_stylebox_override("panel", _style_hover)
	else:
		_bg.add_theme_stylebox_override("panel", _style_normal)
	if _overlay:
		_overlay.queue_redraw()


func _set_hover(v: bool) -> void:
	if hovered == v:
		return
	hovered = v
	_apply_styles()


func _on_mouse_entered() -> void:
	Audio.hover()
	_set_hover(true)


func _on_mouse_exited() -> void:
	_set_hover(false)


func set_selected(v: bool) -> void:
	if selected == v:
		return
	selected = v
	_apply_styles()
	var tw := create_tween()
	tw.tween_property(self, "scale", Vector2(1.018, 1.018) if v else Vector2.ONE, 0.16).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	z_index = 2 if v else 0


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		accept_event()
		chosen.emit(hero_id)
	elif event is InputEventKey and event.pressed and (event.keycode == KEY_ENTER or event.keycode == KEY_SPACE):
		accept_event()
		chosen.emit(hero_id)
