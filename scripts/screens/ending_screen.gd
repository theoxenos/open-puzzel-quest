class_name EndingScreen
extends Control
## Victory epilogue once the Hollow King is defeated.

signal new_run_pressed
signal title_pressed

var run: RunState
var _done := false


func _init(p_run: RunState) -> void:
	run = p_run


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(Backdrop.new().setup("res://assets/art/victory_bg.png", 0.22, 0.78, 0.86, 0.22, 1.03, Vector2(0.5, 0.45)))
	add_child(EmberField.new(38, true, 3.2, [Color("#ffd27a"), Color("#ffb04a"), Color("#ffe7a8")]))

	var eyebrow := GrimUI.label("T H E   H O L L O W   C R O W N   I S   B R O K E N", 17, Color("#f6d994"), "eyebrow_wide", HORIZONTAL_ALIGNMENT_CENTER)
	eyebrow.anchor_right = 1.0
	eyebrow.offset_top = 24
	eyebrow.offset_bottom = 50
	eyebrow.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.85))
	eyebrow.add_theme_constant_override("shadow_offset_y", 2)
	add_child(eyebrow)

	var title := GrimUI.label("DAWN OVER THE OBSIDIAN KEEP", 52, Color("#f3d590"), "display", HORIZONTAL_ALIGNMENT_CENTER)
	title.anchor_right = 1.0
	title.offset_top = 46
	title.offset_bottom = 112
	title.add_theme_color_override("font_outline_color", Color(0.07, 0.04, 0.03, 0.92))
	title.add_theme_constant_override("outline_size", 9)
	GrimUI.shadowed(title, Color(0, 0, 0, 0.7), 4)
	add_child(title)

	var orn := Ornament.new(Color("#f2cd81"), 0.7, 500.0, 4.5)
	orn.anchor_left = 0.5
	orn.anchor_right = 0.5
	orn.offset_left = -250
	orn.offset_right = 250
	orn.offset_top = 112
	orn.offset_bottom = 132
	add_child(orn)

	# Main panel
	var panel := PanelContainer.new()
	panel.anchor_left = 0.5
	panel.anchor_right = 0.5
	panel.anchor_top = 0.0
	panel.anchor_bottom = 0.0
	panel.offset_left = -600
	panel.offset_right = 600
	panel.offset_top = 150
	panel.offset_bottom = 732
	panel.add_theme_stylebox_override("panel", GrimUI.make_style(Color(0.052, 0.042, 0.058, 0.94), Color(0.58, 0.44, 0.25, 0.9), 2, 5, 0, 0, true))
	add_child(panel)
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 38)
	margin.add_theme_constant_override("margin_right", 38)
	margin.add_theme_constant_override("margin_top", 32)
	margin.add_theme_constant_override("margin_bottom", 30)
	panel.add_child(margin)
	var hbox := HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 34)
	margin.add_child(hbox)

	# Left: portrait + identity
	var left := VBoxContainer.new()
	left.custom_minimum_size = Vector2(280, 0)
	left.add_theme_constant_override("separation", 8)
	hbox.add_child(left)
	var hero: Dictionary = run.hero()
	var pframe := PanelContainer.new()
	pframe.custom_minimum_size = Vector2(280, 300)
	pframe.add_theme_stylebox_override("panel", GrimUI.make_style(Color(0.03, 0.025, 0.035, 1.0), hero.accent, 2, 3, 5, 5))
	left.add_child(pframe)
	var portrait := TextureRect.new()
	portrait.texture = GrimUI.load_tex(String(hero.portrait))
	portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	portrait.clip_contents = true
	portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pframe.add_child(portrait)
	var name_l := GrimUI.label(String(hero.name), 27, GrimUI.C_PARCHMENT, "heading", HORIZONTAL_ALIGNMENT_CENTER)
	left.add_child(name_l)
	var role_l := GrimUI.label("%s  ·  LEVEL %d" % [String(hero.epithet), run.level], 15, GrimUI.with_alpha(hero.accent.lerp(GrimUI.C_GOLD_BRIGHT, 0.3), 0.95), "eyebrow", HORIZONTAL_ALIGNMENT_CENTER)
	left.add_child(role_l)
	var hpline := Ornament.new(GrimUI.C_GOLD, 0.45, 200.0, 3.0)
	left.add_child(hpline)
	var hp_l := GrimUI.label("HP  %d / %d" % [run.hp, run.max_hp], 18, GrimUI.C_TEXT, "body_medium", HORIZONTAL_ALIGNMENT_CENTER)
	left.add_child(hp_l)
	var gold_l := GrimUI.label("GOLD  %s" % GrimUI.num(run.gold), 18, Color("#f0c869"), "body_medium", HORIZONTAL_ALIGNMENT_CENTER)
	left.add_child(gold_l)

	# Right: epilogue + stats + relics
	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.add_theme_constant_override("separation", 10)
	hbox.add_child(right)

	var epi_title := GrimUI.label("THE  PILGRIM'S  END", 14, GrimUI.with_alpha(GrimUI.C_GOLD_BRIGHT, 0.9), "eyebrow")
	right.add_child(epi_title)
	var epilogue := _epilogue(String(hero.id))
	var epi_l := GrimUI.wrapped_label(epilogue, 20, GrimUI.C_TEXT.lerp(GrimUI.C_PARCHMENT, 0.3), "body_medium")
	epi_l.add_theme_constant_override("line_spacing", 1)
	right.add_child(epi_l)
	var orn2 := Ornament.new(GrimUI.C_GOLD, 0.4, 300.0, 3.5)
	orn2.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.add_child(orn2)

	var stats_title := GrimUI.label("DEEDS  OF  THE  PILGRIMAGE", 14, GrimUI.with_alpha(GrimUI.C_GOLD_BRIGHT, 0.9), "eyebrow")
	right.add_child(stats_title)
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	right.add_child(grid)
	grid.add_child(_stat_tile("sword", "BATTLES WON", str(run.battles_won), Color("#e6b05c")))
	grid.add_child(_stat_tile("flame", "OATHLINE TRIGGERS", str(run.oathlines_total), Color("#f08c52")))
	grid.add_child(_stat_tile("eye", "TURNS TAKEN", str(run.turns_taken), Color("#9fc6df")))
	grid.add_child(_stat_tile("crown", "HERO LEVEL", str(run.level), Color("#f2d38f")))
	grid.add_child(_stat_tile("coin", "GOLD AMASSED", GrimUI.num(run.gold), Color("#f0c869")))
	grid.add_child(_stat_tile("charm", "RELICS BORNE", "%d / %d" % [run.relics.size(), GameData.RELIC_ORDER.size()], Color("#c4a6e0")))

	var relics_title := GrimUI.label("RELICS  CARRIED  TO  THE  END", 14, GrimUI.with_alpha(GrimUI.C_GOLD_BRIGHT, 0.9), "eyebrow")
	right.add_child(relics_title)
	var relic_row := HBoxContainer.new()
	relic_row.add_theme_constant_override("separation", 6)
	right.add_child(relic_row)
	if run.relics.is_empty():
		var rel := GrimUI.label("No relics — only steel, wit and stubbornness.", 17, GrimUI.C_MUTED, "italic")
		relic_row.add_child(rel)
	else:
		for rid in run.relics:
			var rel_data: Dictionary = GameData.RELICS[rid]
			var rc: Color = GameData.RARITY_COLORS.get(rel_data.rarity, GrimUI.C_GOLD)
			var badge := SigilBadge.new(String(rel_data.icon), rc.lerp(GrimUI.C_PARCHMENT, 0.35), 38.0, Color(0.055, 0.045, 0.065, 0.95), GrimUI.with_alpha(rc, 0.7))
			badge.tooltip_text = "%s — %s" % [String(rel_data.name), String(rel_data.desc)]
			badge.mouse_filter = Control.MOUSE_FILTER_STOP
			relic_row.add_child(badge)

	# Buttons
	var buttons := HBoxContainer.new()
	buttons.anchor_left = 0.5
	buttons.anchor_right = 0.5
	buttons.anchor_top = 1.0
	buttons.anchor_bottom = 1.0
	buttons.offset_left = -370
	buttons.offset_right = 370
	buttons.offset_top = -118
	buttons.offset_bottom = -62
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.add_theme_constant_override("separation", 16)
	add_child(buttons)
	var new_btn := GrimUI.make_button("BEGIN A NEW PILGRIMAGE", "primary", 19)
	new_btn.custom_minimum_size = Vector2(370, 54)
	new_btn.pressed.connect(func():
		if _done:
			return
		_done = true
		new_run_pressed.emit()
	)
	buttons.add_child(new_btn)
	var title_btn := GrimUI.make_button("RETURN TO TITLE", "secondary", 18)
	title_btn.custom_minimum_size = Vector2(270, 54)
	title_btn.pressed.connect(func():
		if _done:
			return
		_done = true
		title_pressed.emit()
	)
	buttons.add_child(title_btn)

	var hint := GrimUI.label("The Hollow Crown is broken. A new tale may yet be forged.   [Enter] new pilgrimage  ·  [Esc] title", 14, GrimUI.with_alpha(GrimUI.C_MUTED, 0.85), "italic", HORIZONTAL_ALIGNMENT_CENTER)
	hint.anchor_left = 0.0
	hint.anchor_right = 1.0
	hint.anchor_top = 1.0
	hint.anchor_bottom = 1.0
	hint.offset_top = -38
	hint.offset_bottom = -12
	add_child(hint)

	Audio.play_music("title")
	Audio.sfx("victory", -1.0)
	modulate.a = 0.0
	var tw := create_tween()
	tw.tween_property(self, "modulate:a", 1.0, 0.6).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)


func _stat_tile(icon_kind: String, label_text: String, value_text: String, color: Color) -> PanelContainer:
	var p := PanelContainer.new()
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	p.add_theme_stylebox_override("panel", GrimUI.make_style(Color(0.035, 0.028, 0.042, 0.8), GrimUI.with_alpha(color, 0.32), 1, 3, 12, 8))
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 9)
	p.add_child(h)
	h.add_child(SigilBadge.new(icon_kind, color, 32.0, Color(0.06, 0.05, 0.07, 0.95), GrimUI.with_alpha(color, 0.6)))
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", -3)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(v)
	v.add_child(GrimUI.label(label_text, 10.5, GrimUI.with_alpha(color.lerp(GrimUI.C_PARCHMENT, 0.3), 0.9), "eyebrow"))
	v.add_child(GrimUI.label(value_text, 24, GrimUI.C_PARCHMENT, "heading"))
	return p


func _epilogue(hero_id: String) -> String:
	match hero_id:
		"knight":
			return "Aldric knelt beneath the shattered crown, and for the first time in years the oath he carried felt light. The Hollow King's ash drifted down like snow over the keep. Behind him, the road home was finally quiet. Yet in the far vales, ravens were already carrying word of an empty throne."
		"ranger":
			return "Wren loosed no arrow at the fallen king. She simply turned, and the forest she had guarded for so long seemed to breathe again. The witchfire guttered out. Far below, the Drowned Marches began to drain — and in the wild places, old things stirred at the scent of a crown with no head."
		"sorcerer":
			return "Elowen let the stolen ember fall at last. It struck the throne, burned the Hollow Crown to grey ash, and did not burn her. In the silence after, she heard every pyre that had ever lit her path — and somewhere beyond the mountains, a darker flame answered."
	return "The Hollow Crown is broken and the citadel's witchfire gutters out. The pilgrimage is ended — yet every ending is a seed."


func _unhandled_key_input(event: InputEvent) -> void:
	if not event.pressed or event.echo or _done:
		return
	if event.keycode == KEY_ENTER or event.keycode == KEY_KP_ENTER:
		_done = true
		new_run_pressed.emit()
		accept_event()
	elif event.keycode == KEY_ESCAPE:
		_done = true
		title_pressed.emit()
		accept_event()
