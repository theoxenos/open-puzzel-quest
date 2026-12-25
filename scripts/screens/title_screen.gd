class_name TitleScreen
extends Control
## Main menu over the painted key art.

signal start_new_pressed
signal continue_pressed
signal help_requested
signal quit_pressed

var has_save := false
var continue_info := ""
var _backdrop: Backdrop
var _embers: EmberField
var _sound_btn: Button
var _title_label: Label
var _menu: VBoxContainer
var _time := 0.0
var _tilt := 0.0
var _leaving := false


func _init(p_has_save: bool = false, p_continue_info: String = "") -> void:
	has_save = p_has_save
	continue_info = p_continue_info


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_backdrop = Backdrop.new().setup("res://assets/art/title_bg.png", 0.12, 0.72, 0.86, 0.18, 1.02, Vector2(0.5, 0.48))
	add_child(_backdrop)
	_embers = EmberField.new(42, true, 3.4)
	add_child(_embers)

	# Top eyebrow
	var eyebrow := GrimUI.label("A  G R I M D A R K   M A T C H - T H R E E   R P G", 15, GrimUI.with_alpha(GrimUI.C_GOLD_BRIGHT, 0.92), "eyebrow_wide", HORIZONTAL_ALIGNMENT_CENTER)
	eyebrow.anchor_left = 0.0
	eyebrow.anchor_right = 1.0
	eyebrow.offset_top = 34
	eyebrow.offset_bottom = 60
	eyebrow.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.8))
	eyebrow.add_theme_constant_override("shadow_offset_y", 2)
	add_child(eyebrow)
	var top_orn := Ornament.new(GrimUI.C_GOLD, 0.55, 420.0, 3.5)
	top_orn.anchor_left = 0.5
	top_orn.anchor_right = 0.5
	top_orn.offset_left = -210
	top_orn.offset_right = 210
	top_orn.offset_top = 92
	top_orn.offset_bottom = 112
	add_child(top_orn)

	# Title
	_title_label = GrimUI.label("OATHFALL", 172, Color("#f1d18a"), "title", HORIZONTAL_ALIGNMENT_CENTER)
	_title_label.anchor_left = 0.0
	_title_label.anchor_right = 1.0
	_title_label.offset_top = 106
	_title_label.offset_bottom = 306
	_title_label.add_theme_color_override("font_outline_color", Color(0.075, 0.045, 0.03, 0.95))
	_title_label.add_theme_constant_override("outline_size", 14)
	_title_label.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.72))
	_title_label.add_theme_constant_override("shadow_offset_x", 0)
	_title_label.add_theme_constant_override("shadow_offset_y", 9)
	_title_label.add_theme_constant_override("shadow_outline_size", 8)
	add_child(_title_label)

	# Tagline plate
	var tag_bg := PanelContainer.new()
	tag_bg.add_theme_stylebox_override("panel", GrimUI.make_style(Color(0.035, 0.025, 0.03, 0.72), GrimUI.with_alpha(GrimUI.C_GOLD, 0.38), 1, 2, 18, 7, true))
	tag_bg.anchor_left = 0.5
	tag_bg.anchor_right = 0.5
	tag_bg.offset_left = -345
	tag_bg.offset_right = 345
	tag_bg.offset_top = 316
	tag_bg.offset_bottom = 360
	add_child(tag_bg)
	var tagline := GrimUI.label("SIX SIGILS.   ONE THRONE.   NO MERCY.", 17, GrimUI.C_PARCHMENT, "eyebrow", HORIZONTAL_ALIGNMENT_CENTER)
	tagline.add_theme_constant_override("line_spacing", 0)
	tag_bg.add_child(tagline)

	# Menu
	_menu = VBoxContainer.new()
	_menu.anchor_left = 0.5
	_menu.anchor_right = 0.5
	_menu.anchor_top = 1.0
	_menu.anchor_bottom = 1.0
	_menu.offset_left = -205
	_menu.offset_right = 205
	_menu.offset_top = -390
	_menu.offset_bottom = -42
	_menu.alignment = BoxContainer.ALIGNMENT_END
	_menu.add_theme_constant_override("separation", 11)
	add_child(_menu)

	if has_save:
		if continue_info != "":
			var info_l := GrimUI.label("LAST PILGRIM  ·  %s" % continue_info.to_upper(), 11.5, GrimUI.with_alpha(GrimUI.C_GOLD_BRIGHT, 0.85), "eyebrow", HORIZONTAL_ALIGNMENT_CENTER)
			info_l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.85))
			info_l.add_theme_constant_override("shadow_offset_y", 2)
			_menu.add_child(info_l)
		var cont := GrimUI.make_button("CONTINUE PILGRIMAGE", "primary", 20)
		cont.custom_minimum_size = Vector2(0, 56)
		cont.tooltip_text = continue_info
		cont.pressed.connect(_on_continue)
		_menu.add_child(cont)
		var anew := GrimUI.make_button("NEW PILGRIMAGE", "secondary", 18)
		anew.custom_minimum_size = Vector2(0, 50)
		anew.pressed.connect(_on_new)
		_menu.add_child(anew)
	else:
		var start := GrimUI.make_button("BEGIN THE PILGRIMAGE", "primary", 21)
		start.custom_minimum_size = Vector2(0, 58)
		start.pressed.connect(_on_new)
		_menu.add_child(start)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	_menu.add_child(row)
	var help := GrimUI.make_button("HOW TO PLAY", "secondary", 16)
	help.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	help.custom_minimum_size = Vector2(0, 46)
	help.pressed.connect(func(): help_requested.emit())
	row.add_child(help)
	_sound_btn = GrimUI.make_button(_sound_text(), "secondary", 16)
	_sound_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_sound_btn.custom_minimum_size = Vector2(0, 46)
	_sound_btn.pressed.connect(_on_sound)
	row.add_child(_sound_btn)
	var quit := GrimUI.make_button("QUIT TO DESKTOP", "ghost", 15)
	quit.custom_minimum_size = Vector2(0, 38)
	quit.pressed.connect(func(): quit_pressed.emit())
	_menu.add_child(quit)

	# Footer
	var footer_l := GrimUI.label("IRON & EMBER WORKS  ·  v1.0", 12, GrimUI.with_alpha(GrimUI.C_MUTED, 0.75), "eyebrow_wide")
	footer_l.anchor_top = 1.0
	footer_l.anchor_bottom = 1.0
	footer_l.offset_left = 24
	footer_l.offset_top = -34
	footer_l.offset_bottom = -12
	add_child(footer_l)
	var footer_r := GrimUI.label("A TALE OF THE HOLLOW CROWN", 12, GrimUI.with_alpha(GrimUI.C_MUTED, 0.75), "eyebrow_wide", HORIZONTAL_ALIGNMENT_RIGHT)
	footer_r.anchor_left = 0.0
	footer_r.anchor_right = 1.0
	footer_r.anchor_top = 1.0
	footer_r.anchor_bottom = 1.0
	footer_r.offset_left = 0
	footer_r.offset_right = -24
	footer_r.offset_top = -34
	footer_r.offset_bottom = -12
	add_child(footer_r)

	# Intro animation
	modulate.a = 0.0
	_title_label.position.y -= 6.0
	var tw := create_tween().set_parallel(true)
	tw.tween_property(self, "modulate:a", 1.0, 0.7).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	Audio.play_music("title")


func _sound_text() -> String:
	return "SOUND: OFF" if Audio.muted else "SOUND: ON"


func _on_sound() -> void:
	Audio.toggle_mute()
	_sound_btn.text = _sound_text()


func _on_new() -> void:
	if _leaving:
		return
	_leaving = true
	start_new_pressed.emit()


func _on_continue() -> void:
	if _leaving:
		return
	_leaving = true
	continue_pressed.emit()


func _unhandled_key_input(event: InputEvent) -> void:
	if not event.pressed or event.echo or _leaving:
		return
	if event.keycode == KEY_H or event.keycode == KEY_F1:
		help_requested.emit()
		accept_event()
	elif event.keycode == KEY_M:
		Audio.toggle_mute()
		if _sound_btn:
			_sound_btn.text = _sound_text()
		accept_event()
	elif event.keycode == KEY_ENTER or event.keycode == KEY_KP_ENTER:
		if has_save:
			_on_continue()
		else:
			_on_new()
		accept_event()


func _process(delta: float) -> void:
	_time += delta
	if _title_label:
		# Very gentle breathing highlight, like firelight on gilded letters.
		var breathe := 0.5 + 0.5 * sin(_time * 0.9)
		_title_label.modulate = Color(1.0, 0.955 + 0.035 * breathe, 0.88 + 0.07 * breathe, 1.0)
