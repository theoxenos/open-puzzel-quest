class_name DefeatScreen
extends Control
## Shown when the hero falls. Offers an immediate retry from the pre-battle snapshot.

signal retry_pressed
signal title_pressed

var result: Dictionary = {}
var _done := false


func _init(p_result: Dictionary = {}) -> void:
	result = p_result


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(Backdrop.new().setup("res://assets/art/title_bg.png", 0.84, 0.9, 0.94, 0.4, 1.08, Vector2(0.5, 0.4)))
	add_child(EmberField.new(26, false, 3.2, [Color("#a83a2e"), Color("#d9633f"), Color("#e2b15a")]))

	var panel := PanelContainer.new()
	panel.anchor_left = 0.5
	panel.anchor_right = 0.5
	panel.anchor_top = 0.5
	panel.anchor_bottom = 0.5
	panel.offset_left = -440
	panel.offset_right = 440
	panel.offset_top = -310
	panel.offset_bottom = 310
	panel.add_theme_stylebox_override("panel", GrimUI.make_style(Color(0.052, 0.038, 0.052, 0.97), Color(0.55, 0.25, 0.22, 0.95), 2, 5, 0, 0, true))
	add_child(panel)
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 46)
	margin.add_theme_constant_override("margin_right", 46)
	margin.add_theme_constant_override("margin_top", 34)
	margin.add_theme_constant_override("margin_bottom", 32)
	panel.add_child(margin)
	var v := VBoxContainer.new()
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", 10)
	margin.add_child(v)

	var eyebrow := GrimUI.label("T H E   O A T H   I S   B R O K E N", 16, Color("#e38b6f"), "eyebrow_wide", HORIZONTAL_ALIGNMENT_CENTER)
	v.add_child(eyebrow)
	var title := GrimUI.label("YOU HAVE FALLEN", 62, Color("#e8b07a"), "display", HORIZONTAL_ALIGNMENT_CENTER)
	title.add_theme_color_override("font_outline_color", Color(0.08, 0.03, 0.03, 0.95))
	title.add_theme_constant_override("outline_size", 8)
	GrimUI.shadowed(title, Color(0, 0, 0, 0.7), 4)
	v.add_child(title)
	var orn := Ornament.new(Color("#c7745a"), 0.75, 340.0, 4.5)
	v.add_child(orn)

	var enemy_badge := SigilBadge.new("enemycrest", Color("#d6a08a"), 76.0, Color(0.07, 0.05, 0.065, 0.98), Color(0.6, 0.3, 0.25, 0.9))
	v.add_child(enemy_badge)

	var enemy_name := String(result.get("enemy_name", "Your foe"))
	var foe := GrimUI.label("%s stands over you." % enemy_name, 26, GrimUI.C_PARCHMENT, "heading", HORIZONTAL_ALIGNMENT_CENTER)
	v.add_child(foe)
	var turns := int(result.get("turns", 0))
	var story := "The battle lasted %d turns. Darkness takes the citadel's due — but your tale is not yet written." % turns
	var story_l := GrimUI.wrapped_label(story, 19, GrimUI.C_TEXT, "italic", HORIZONTAL_ALIGNMENT_CENTER)
	story_l.add_theme_constant_override("line_spacing", 0)
	v.add_child(story_l)

	var tip_text := String(result.get("tip", "Use the gold markers as a hint, look for cascades, and spend Aether before you swap. Every Oathline trigger restores Aether, and if no legal swap remains the board redeals."))
	var tip_panel := PanelContainer.new()
	tip_panel.add_theme_stylebox_override("panel", GrimUI.make_style(Color(0.03, 0.024, 0.035, 0.7), GrimUI.with_alpha(GrimUI.C_GOLD, 0.28), 1, 3, 18, 11))
	v.add_child(tip_panel)
	var tip_l := GrimUI.wrapped_label(tip_text, 17, GrimUI.with_alpha(GrimUI.C_TEXT, 0.92), "body_medium", HORIZONTAL_ALIGNMENT_CENTER)
	tip_panel.add_child(tip_l)

	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(0, 6)
	v.add_child(spacer)

	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.add_theme_constant_override("separation", 14)
	v.add_child(buttons)
	var title_btn := GrimUI.make_button("RETURN TO TITLE", "secondary", 17)
	title_btn.custom_minimum_size = Vector2(230, 52)
	title_btn.pressed.connect(func():
		if _done:
			return
		_done = true
		title_pressed.emit()
	)
	buttons.add_child(title_btn)
	var retry_btn := GrimUI.make_button("RISE AGAIN  ·  RETRY", "primary", 19)
	retry_btn.custom_minimum_size = Vector2(320, 52)
	retry_btn.pressed.connect(_retry)
	buttons.add_child(retry_btn)

	var hint := GrimUI.label("Retrying restores your hero and relics exactly as they were before this battle.  [Enter] retry  ·  [Esc] title", 14, GrimUI.with_alpha(GrimUI.C_MUTED, 0.85), "italic", HORIZONTAL_ALIGNMENT_CENTER)
	hint.anchor_left = 0.0
	hint.anchor_right = 1.0
	hint.anchor_top = 1.0
	hint.anchor_bottom = 1.0
	hint.offset_top = -36
	hint.offset_bottom = -12
	add_child(hint)

	Audio.stop_music(0.4)
	Audio.sfx("defeat", -2.0)
	modulate.a = 0.0
	var tw := create_tween()
	tw.tween_property(self, "modulate:a", 1.0, 0.45).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)


func _retry() -> void:
	if _done:
		return
	_done = true
	retry_pressed.emit()


func _unhandled_key_input(event: InputEvent) -> void:
	if not event.pressed or event.echo or _done:
		return
	if event.keycode == KEY_ENTER or event.keycode == KEY_KP_ENTER or event.keycode == KEY_R:
		_retry()
		accept_event()
	elif event.keycode == KEY_ESCAPE:
		_done = true
		title_pressed.emit()
		accept_event()
