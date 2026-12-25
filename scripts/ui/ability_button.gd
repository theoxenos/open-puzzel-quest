class_name AbilityButton
extends Control
## Ornate clickable ability card used in the battle hero panel.

signal pressed(index: int)

var index := 0
var ability_id := ""
var ability: Dictionary = {}
var accent := GrimUI.C_GOLD
var enabled := true
var hovered := false
var _flash := 0.0
var _time := 0.0


func _init(p_index: int = 0, p_ability_id: String = "", p_accent: Color = GrimUI.C_GOLD) -> void:
	index = p_index
	ability_id = p_ability_id
	accent = p_accent


func _ready() -> void:
	ability = GameData.ABILITIES[ability_id]
	custom_minimum_size = Vector2(0, 88)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = Control.FOCUS_ALL
	mouse_entered.connect(func():
		if enabled:
			hovered = true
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


func set_enabled(value: bool) -> void:
	enabled = value
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if enabled else Control.CURSOR_ARROW
	if not enabled:
		hovered = false
	queue_redraw()


func flash() -> void:
	_flash = 1.0
	queue_redraw()


func _process(delta: float) -> void:
	_time += delta
	if _flash > 0.0:
		_flash = maxf(0.0, _flash - delta * 2.8)
		queue_redraw()
	if enabled and hovered:
		queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		accept_event()
		if enabled:
			pressed.emit(index)
		else:
			Audio.sfx("error", -12.0)
	elif event is InputEventKey and event.pressed and (event.keycode == KEY_ENTER or event.keycode == KEY_KP_ENTER or event.keycode == KEY_SPACE):
		accept_event()
		if enabled:
			pressed.emit(index)


func _draw() -> void:
	var w := size.x
	var h := size.y
	var live := enabled and hovered
	var alpha := 1.0 if enabled else 0.52
	var border := accent.lerp(GrimUI.C_GOLD_BRIGHT, 0.35) if live else accent
	border.a = (0.95 if live else 0.42) * alpha
	var bg := Color(0.088, 0.07, 0.105, 0.97) if live else Color(0.055, 0.046, 0.068, 0.93)
	bg.a *= alpha
	var sb := GrimUI.make_style(bg, border, 2 if live else 1, 4, 0, 0, true)
	sb.shadow_size = 16 if live else 8
	sb.shadow_color = Color(0, 0, 0, 0.42)
	sb.shadow_offset = Vector2(0, 4)
	draw_style_box(sb, Rect2(Vector2.ZERO, size))
	GrimUI.draw_corner_brackets(self, Rect2(Vector2.ZERO, size).grow(-3.5), GrimUI.with_alpha(accent, (0.9 if live else 0.5) * alpha), 12.0, 1.8)
	# Icon medallion
	var c := Vector2(40.0, h * 0.5)
	draw_circle(c, 23.0, Color(0.035, 0.028, 0.044, 0.98 * alpha))
	draw_arc(c, 23.0, 0.0, TAU, 36, GrimUI.with_alpha(accent, (0.95 if live else 0.62) * alpha), 2.0, true)
	if live:
		draw_arc(c, 26.5, 0.0, TAU, 36, GrimUI.with_alpha(accent.lerp(GrimUI.C_GOLD_BRIGHT, 0.4), 0.35), 1.2, true)
	var icon_col := accent.lerp(GrimUI.C_PARCHMENT, 0.35) if enabled else Color(0.55, 0.52, 0.5)
	GrimSigils.draw_icon(self, c, 13.5, String(ability.icon), GrimUI.with_alpha(icon_col, alpha), Color(0.035, 0.028, 0.044, alpha))

	# Title
	var tf := GrimUI.font("heading")
	var title_col := GrimUI.C_PARCHMENT.lerp(GrimUI.C_GOLD_BRIGHT, 0.25 if live else 0.0)
	title_col.a = alpha
	draw_string(tf, Vector2(74.0, 25.0), String(ability.name), HORIZONTAL_ALIGNMENT_LEFT, w - 90.0, 18, title_col)

	# Cost + hotkey line
	var cf := GrimUI.font("eyebrow")
	GrimUI.draw_diamond(self, Vector2(78.5, 39.0), 3.2, Color(0.56, 0.8, 0.92, 0.95 * alpha))
	draw_string(cf, Vector2(86.0, 43.0), "%d  AETHER   ·   KEY  [%d]" % [int(ability.cost), index + 1], HORIZONTAL_ALIGNMENT_LEFT, w - 100.0, 10, Color(0.58, 0.82, 0.94, 0.94 * alpha))

	# Description
	var df := GrimUI.font("body")
	var dcol := GrimUI.with_alpha(GrimUI.C_TEXT.lerp(GrimUI.C_PARCHMENT, 0.2), 0.93 * alpha)
	draw_multiline_string(df, Vector2(74.0, 62.0), String(ability.desc), HORIZONTAL_ALIGNMENT_LEFT, w - 88.0, 15, 2, dcol)

	if _flash > 0.0:
		draw_rect(Rect2(Vector2.ZERO, size), Color(1.0, 0.88, 0.6, 0.22 * _flash))
	if live:
		# Animated corner glint
		var p := 0.5 + 0.5 * sin(_time * 4.0)
		draw_circle(Vector2(w - 15.0, 15.0), 2.2, Color(1.0, 0.88, 0.6, 0.3 + 0.4 * p))
