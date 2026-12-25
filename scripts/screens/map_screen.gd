class_name MapScreen
extends Control
## Overworld map: painted map, node medallions, branching pilgrimage path and HUD.

signal node_chosen(node_id: String)
signal help_requested
signal title_requested

var run: RunState
var _map_tex: Texture2D
var _nodes: Dictionary = {}
var _available: Array[String] = []
var _info_label: Label
var _info_badge: SigilBadge
var _sound_btn: Button
var _progress_label: Label
var _hud_act_label: Label
var _hp_bar: MiniBar
var _hp_label: Label
var _hovered_id := ""
var _time := 0.0
var _leaving := false
var _hud_layer: Control


class MiniBar extends Control:
	var ratio := 1.0
	var fill := Color("#b8483c")

	func _init(p_ratio: float = 1.0, p_fill: Color = Color("#b8483c")) -> void:
		ratio = p_ratio
		fill = p_fill
		custom_minimum_size = Vector2(160, 15)
		size_flags_vertical = Control.SIZE_SHRINK_CENTER
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		GrimUI.draw_bar(self, Rect2(Vector2.ZERO, size), ratio, fill, Color(0.04, 0.032, 0.042, 0.95), GrimUI.with_alpha(GrimUI.C_GOLD, 0.65))


func _init(p_run: RunState) -> void:
	run = p_run


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_map_tex = GrimUI.load_tex("res://assets/art/map_bg.png")
	_available = run.available_nodes()
	resized.connect(_layout_nodes)

	add_child(EmberField.new(18, true, 2.2, [Color("#ffd58a"), Color("#ffb45e"), Color("#e8c186")]))

	# Nodes
	for id in GameData.NODES:
		var data: Dictionary = GameData.NODES[id]
		var state := "locked"
		if _available.has(id):
			state = "available"
		elif run.cleared.has(id):
			state = "cleared"
		var node := MapNodeButton.new(id, data, state)
		node.node_pressed.connect(_on_node_pressed)
		node.node_hovered.connect(_on_node_hovered)
		add_child(node)
		_nodes[id] = node
	_layout_nodes()

	_hud_layer = Control.new()
	_hud_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_hud_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_hud_layer)
	_build_hud()
	_build_bottom_bar()

	# Entrance
	for id in _nodes:
		var n: MapNodeButton = _nodes[id]
		n.modulate.a = 0.0
		var tw := create_tween()
		tw.tween_interval(0.05 + float(_nodes.keys().find(id)) * 0.035)
		tw.tween_property(n, "modulate:a", 1.0, 0.28)
	modulate.a = 0.0
	var tw2 := create_tween()
	tw2.tween_property(self, "modulate:a", 1.0, 0.35).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	Audio.play_music("map")


func _map_area() -> Rect2:
	return Rect2(0.0, 86.0, size.x, maxf(100.0, size.y - 178.0))


func _point_for(node_id: String) -> Vector2:
	var area := _map_area()
	if node_id == "start":
		var sp: Vector2 = GameData.START_POS
		return Vector2(area.position.x + sp.x * area.size.x, area.position.y + sp.y * area.size.y)
	var p: Vector2 = GameData.NODES[node_id].pos
	return Vector2(area.position.x + p.x * area.size.x, area.position.y + p.y * area.size.y)


func _layout_nodes() -> void:
	if _nodes.is_empty():
		return
	for id in _nodes:
		var node: MapNodeButton = _nodes[id]
		var pt := _point_for(id)
		node.position = pt - MapNodeButton.CENTER


func _current_act_index() -> int:
	if not _available.is_empty():
		return int(GameData.NODES[_available[0]].act)
	if GameData.NODES.has(run.current_node):
		return int(GameData.NODES[run.current_node].act)
	return 0


func _build_hud() -> void:
	var hero: Dictionary = run.hero()
	var bar := HBoxContainer.new()
	bar.anchor_right = 1.0
	bar.offset_left = 22
	bar.offset_right = -22
	bar.offset_top = 10
	bar.offset_bottom = 70
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_layer.add_child(bar)

	# Left: portrait + name + HP
	var left := HBoxContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.add_theme_constant_override("separation", 11)
	left.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.add_child(left)
	var pframe := PanelContainer.new()
	pframe.custom_minimum_size = Vector2(54, 54)
	pframe.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	pframe.add_theme_stylebox_override("panel", GrimUI.make_style(Color(0.035, 0.028, 0.04, 1.0), hero.accent, 2, 3, 2, 2))
	pframe.mouse_filter = Control.MOUSE_FILTER_IGNORE
	left.add_child(pframe)
	var ptex := TextureRect.new()
	ptex.texture = GrimUI.load_tex(String(hero.portrait))
	ptex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ptex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	ptex.clip_contents = true
	ptex.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pframe.add_child(ptex)
	var lv := VBoxContainer.new()
	lv.add_theme_constant_override("separation", 0)
	lv.alignment = BoxContainer.ALIGNMENT_CENTER
	lv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	left.add_child(lv)
	var nrow := HBoxContainer.new()
	nrow.add_theme_constant_override("separation", 9)
	nrow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lv.add_child(nrow)
	nrow.add_child(GrimUI.label(String(hero.name), 20, GrimUI.C_PARCHMENT, "heading"))
	var lvl := GrimUI.label("LEVEL %d" % run.level, 11, hero.accent.lerp(GrimUI.C_GOLD_BRIGHT, 0.35), "eyebrow")
	lvl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	nrow.add_child(lvl)
	var hrow := HBoxContainer.new()
	hrow.add_theme_constant_override("separation", 8)
	hrow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lv.add_child(hrow)
	_hp_bar = MiniBar.new(float(run.hp) / float(run.max_hp))
	hrow.add_child(_hp_bar)
	_hp_label = GrimUI.label("%d / %d HP" % [run.hp, run.max_hp], 15, GrimUI.C_TEXT, "body_medium")
	_hp_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hrow.add_child(_hp_label)

	# Center: current act
	var center := VBoxContainer.new()
	center.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	center.alignment = BoxContainer.ALIGNMENT_CENTER
	center.add_theme_constant_override("separation", -2)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.add_child(center)
	var eyebrow := GrimUI.label("T H E   P I L G R I M A G E", 11.5, GrimUI.with_alpha(GrimUI.C_GOLD_BRIGHT, 0.85), "eyebrow", HORIZONTAL_ALIGNMENT_CENTER)
	center.add_child(eyebrow)
	var act: Dictionary = GameData.ACTS[clampi(_current_act_index(), 0, 2)]
	_hud_act_label = GrimUI.label("%s  ·  %s" % [String(act.roman).to_upper(), String(act.name).to_upper()], 20, Color("#f0d08c"), "heading", HORIZONTAL_ALIGNMENT_CENTER)
	GrimUI.shadowed(_hud_act_label, Color(0, 0, 0, 0.8), 2)
	center.add_child(_hud_act_label)

	# Right: resources + buttons
	var right := HBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.alignment = BoxContainer.ALIGNMENT_END
	right.add_theme_constant_override("separation", 8)
	bar.add_child(right)
	right.add_child(_hud_pill("coin", GrimUI.num(run.gold), Color("#f0c869"), "Gold — spend it at camp."))
	right.add_child(_hud_pill("potion", "%d / %d" % [run.potions, run.max_potions], Color("#e08578"), "Healing Draughts — restore 16 HP in battle (P)."))
	right.add_child(_hud_pill("charm", str(run.relics.size()), Color("#c9a6e2"), "Relics carried: %d" % run.relics.size()))
	var help_btn := GrimUI.make_button("HELP", "secondary", 13, true)
	help_btn.set_meta("compact", true)
	help_btn.custom_minimum_size = Vector2(0, 38)
	help_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	help_btn.pressed.connect(func(): help_requested.emit())
	right.add_child(help_btn)
	_sound_btn = GrimUI.make_button("SOUND ON" if not Audio.muted else "SOUND OFF", "secondary", 13, true)
	_sound_btn.set_meta("compact", true)
	_sound_btn.custom_minimum_size = Vector2(0, 38)
	_sound_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_sound_btn.pressed.connect(_toggle_sound)
	right.add_child(_sound_btn)
	var title_btn := GrimUI.make_button("SAVE & TITLE", "ghost", 13, true)
	title_btn.set_meta("compact", true)
	title_btn.custom_minimum_size = Vector2(0, 38)
	title_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	title_btn.tooltip_text = "Your progress is saved automatically. Return to the title screen."
	title_btn.pressed.connect(func(): title_requested.emit())
	right.add_child(title_btn)


func _hud_pill(icon_kind: String, text: String, color: Color, tip: String = "") -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", GrimUI.make_style(Color(0.05, 0.04, 0.058, 0.92), GrimUI.with_alpha(color, 0.42), 1, 3, 9, 2))
	p.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	p.mouse_filter = Control.MOUSE_FILTER_PASS
	if tip != "":
		p.tooltip_text = tip
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 6)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_child(h)
	h.add_child(SigilBadge.new(icon_kind, color, 26.0, Color(0.06, 0.048, 0.07, 0.95), GrimUI.with_alpha(color, 0.65)))
	var l := GrimUI.label(text, 15, color.lerp(GrimUI.C_PARCHMENT, 0.45), "label")
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(l)
	return p


func _build_bottom_bar() -> void:
	# Info strip
	var panel := PanelContainer.new()
	panel.anchor_left = 0.5
	panel.anchor_right = 0.5
	panel.anchor_top = 1.0
	panel.anchor_bottom = 1.0
	panel.offset_left = -430
	panel.offset_right = 430
	panel.offset_top = -108
	panel.offset_bottom = -56
	panel.add_theme_stylebox_override("panel", GrimUI.make_style(Color(0.038, 0.03, 0.045, 0.93), GrimUI.with_alpha(GrimUI.C_GOLD, 0.45), 1, 3, 16, 6, true))
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_layer.add_child(panel)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 10)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(h)
	_info_badge = SigilBadge.new("eye", GrimUI.C_GOLD, 30.0, Color(0.065, 0.05, 0.072, 0.95), GrimUI.with_alpha(GrimUI.C_GOLD, 0.65))
	_info_badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(_info_badge)
	_info_label = GrimUI.label("Choose a glowing medallion to continue your pilgrimage.  Hover any node for details.", 17, GrimUI.C_TEXT, "body_medium")
	_info_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_info_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_info_label.clip_text = true
	_info_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	h.add_child(_info_label)

	_progress_label = GrimUI.label("", 12, GrimUI.with_alpha(GrimUI.C_MUTED, 0.85), "eyebrow")
	_progress_label.anchor_top = 1.0
	_progress_label.anchor_bottom = 1.0
	_progress_label.offset_left = 24
	_progress_label.offset_top = -40
	_progress_label.offset_bottom = -16
	_hud_layer.add_child(_progress_label)
	var hint := GrimUI.label("H  HELP   ·   M  SOUND   ·   1-9  TRAVEL", 12, GrimUI.with_alpha(GrimUI.C_MUTED, 0.75), "eyebrow", HORIZONTAL_ALIGNMENT_RIGHT)
	hint.anchor_left = 0.0
	hint.anchor_right = 1.0
	hint.anchor_top = 1.0
	hint.anchor_bottom = 1.0
	hint.offset_right = -24
	hint.offset_top = -40
	hint.offset_bottom = -16
	_hud_layer.add_child(hint)
	_refresh_progress()


func _refresh_progress() -> void:
	_progress_label.text = "PILGRIM'S PATH  ·  %d / %d NODES CLEARED" % [run.cleared.size(), GameData.NODES.size()]


func _toggle_sound() -> void:
	Audio.toggle_mute()
	if _sound_btn:
		_sound_btn.text = "SOUND ON" if not Audio.muted else "SOUND OFF"


func _default_info() -> void:
	_info_badge.kind = "eye"
	_info_badge.icon_color = GrimUI.C_GOLD
	_info_badge.ring_color = GrimUI.with_alpha(GrimUI.C_GOLD, 0.65)
	_info_badge.queue_redraw()
	_info_label.text = "Choose a glowing medallion to continue your pilgrimage.  Hover any node for details."
	_info_label.add_theme_color_override("font_color", GrimUI.C_TEXT)


func _on_node_hovered(id: String, entered: bool) -> void:
	if entered:
		_hovered_id = id
		_show_info_for(id)
	elif _hovered_id == id:
		_hovered_id = ""
		_default_info()


func _show_info_for(id: String) -> void:
	var data: Dictionary = GameData.NODES[id]
	var state := "locked"
	if _available.has(id):
		state = "available"
	elif run.cleared.has(id):
		state = "cleared"
	var color := GrimUI.C_GOLD if state == "available" else (Color("#93ad86") if state == "cleared" else GrimUI.C_MUTED)
	_info_badge.kind = "camp" if data.type == "camp" else "crossed_swords"
	_info_badge.icon_color = color
	_info_badge.ring_color = GrimUI.with_alpha(color, 0.65)
	_info_badge.queue_redraw()
	var text := ""
	if data.type == "camp":
		text = "%s — Rest, train or meditate by the fire, and trade with the Lantern Merchant." % String(data.label)
		if state == "cleared":
			text += "  (Camp visited.)"
		elif state == "available":
			text += "  Click to make camp."
	else:
		var e: Dictionary = GameData.ENEMIES[String(data.enemy)]
		var kind_txt := ""
		if e.kind == "elite":
			kind_txt = "Elite  ·  "
		elif e.kind == "boss":
			kind_txt = "Final Boss  ·  "
		text = "%s — %s%s (%s).  HP %d  ·  %d gold  ·  %d XP." % [String(data.label), kind_txt, String(e.name), String(e.epithet), int(e.max_hp), int(e.gold), int(e.xp)]
		if state == "available":
			text += "  Click to give battle."
		elif state == "cleared":
			text += "  Slain."
		else:
			text += "  Path sealed for now."
	_info_label.text = text
	_info_label.add_theme_color_override("font_color", GrimUI.C_PARCHMENT if state == "available" else (GrimUI.C_TEXT if state != "locked" else GrimUI.C_MUTED))


func _on_node_pressed(id: String) -> void:
	if _leaving:
		return
	if not _available.has(id):
		Audio.sfx("error", -8.0)
		_show_info_for(id)
		return
	_leaving = true
	Audio.sfx("turn", -8.0)
	for n in _nodes.values():
		(n as MapNodeButton).mouse_filter = Control.MOUSE_FILTER_IGNORE
	node_chosen.emit(id)


func _unhandled_key_input(event: InputEvent) -> void:
	if not event.pressed or event.echo or _leaving:
		return
	if event.keycode == KEY_H or event.keycode == KEY_F1:
		help_requested.emit()
		accept_event()
	elif event.keycode == KEY_M:
		_toggle_sound()
		accept_event()
	elif event.keycode >= KEY_1 and event.keycode <= KEY_9:
		var idx := int(event.keycode) - int(KEY_1)
		var avail := run.available_nodes()
		if idx < avail.size():
			_on_node_pressed(avail[idx])
			accept_event()


func _process(delta: float) -> void:
	_time += delta
	queue_redraw()


func _draw() -> void:
	var full := Rect2(Vector2.ZERO, size)
	# Painted parchment map
	if _map_tex != null:
		GrimUI.draw_cover(self, _map_tex, full, 1.01, Vector2(0.5, 0.5))
	else:
		draw_rect(full, Color("#1a1712"))
		GrimUI.draw_vertical_gradient(self, full, Color("#2a2319"), Color("#0f0d0b"), 20)
	# Tonal scrims for legibility
	draw_rect(full, Color(0.032, 0.024, 0.028, 0.36))
	GrimUI.draw_vertical_gradient(self, Rect2(0, 0, size.x, 140), Color(0.02, 0.016, 0.024, 0.96), Color(0.02, 0.016, 0.024, 0.0), 22)
	GrimUI.draw_vertical_gradient(self, Rect2(0, size.y - 190, size.x, 190), Color(0.02, 0.016, 0.024, 0.0), Color(0.02, 0.016, 0.024, 0.96), 24)
	GrimUI.draw_horizontal_gradient(self, Rect2(0, 0, 210, size.y), Color(0.02, 0.016, 0.024, 0.62), Color(0.02, 0.016, 0.024, 0.0), 18)
	GrimUI.draw_horizontal_gradient(self, Rect2(size.x - 210, 0, 210, size.y), Color(0.02, 0.016, 0.024, 0.0), Color(0.02, 0.016, 0.024, 0.62), 18)

	_draw_act_labels()
	_draw_edges()

	# HUD bottom hairline
	draw_line(Vector2(0, size.y - 86), Vector2(size.x, size.y - 86), GrimUI.with_alpha(GrimUI.C_GOLD, 0.28), 1.0)
	draw_line(Vector2(0, 78), Vector2(size.x, 78), GrimUI.with_alpha(GrimUI.C_GOLD, 0.28), 1.0)
	GrimUI.draw_diamond(self, Vector2(size.x * 0.5, 78), 4.0, GrimUI.with_alpha(GrimUI.C_GOLD, 0.65))


func _draw_act_labels() -> void:
	var cur := _current_act_index()
	var area := _map_area()
	var specs := [
		[0, 0.140, 0.245],
		[1, 0.480, 0.230],
		[2, 0.822, 0.235],
	]
	var f_small := GrimUI.font("eyebrow")
	var f_big := GrimUI.font("heading")
	for spec in specs:
		var idx: int = int(spec[0])
		var act: Dictionary = GameData.ACTS[idx]
		var x: float = area.position.x + float(spec[1]) * area.size.x
		var y: float = area.position.y + float(spec[2]) * area.size.y
		var is_cur: bool = idx == cur
		var accent: Color = act.accent
		var alpha := 1.0 if is_cur else 0.82
		var ribbon := Rect2(x - 182.0, y - 54.0, 364.0, 88.0)
		var rb := GrimUI.make_style(Color(0.026, 0.02, 0.028, 0.80 if is_cur else 0.64), GrimUI.with_alpha(accent, 0.62 if is_cur else 0.3), 1, 4, 0, 0, true)
		rb.shadow_size = 14
		rb.shadow_color = Color(0, 0, 0, 0.4)
		rb.shadow_offset = Vector2(0, 4)
		draw_style_box(rb, ribbon)
		GrimUI.draw_corner_brackets(self, ribbon.grow(-4.0), GrimUI.with_alpha(accent, (0.9 if is_cur else 0.5) * alpha), 12.0, 1.8)
		draw_string(f_small, Vector2(x - 170.0, y - 22.0), String(act.roman).to_upper(), HORIZONTAL_ALIGNMENT_CENTER, 340.0, 13, Color(0, 0, 0, 0.85 * alpha))
		draw_string(f_small, Vector2(x - 170.0, y - 24.0), String(act.roman).to_upper(), HORIZONTAL_ALIGNMENT_CENTER, 340.0, 13, Color(accent.r, accent.g, accent.b, alpha).lerp(GrimUI.C_GOLD_BRIGHT, 0.25))
		var name_text := String(act.name).to_upper()
		var name_col := Color(0.96, 0.88, 0.72).lerp(Color(accent.r, accent.g, accent.b), 0.18)
		name_col.a = alpha
		draw_string(f_big, Vector2(x - 175.0 + 2.0, y + 8.0), name_text, HORIZONTAL_ALIGNMENT_CENTER, 350.0, 26, Color(0, 0, 0, 0.85))
		draw_string(f_big, Vector2(x - 175.0, y + 6.0), name_text, HORIZONTAL_ALIGNMENT_CENTER, 350.0, 26, name_col)
		var lw := 128.0 if is_cur else 84.0
		draw_line(Vector2(x - lw, y + 18.0), Vector2(x - 11.0, y + 18.0), Color(accent.r, accent.g, accent.b, 0.7 * alpha), 1.2, true)
		draw_line(Vector2(x + 11.0, y + 18.0), Vector2(x + lw, y + 18.0), Color(accent.r, accent.g, accent.b, 0.7 * alpha), 1.2, true)
		GrimUI.draw_diamond(self, Vector2(x, y + 18.0), 4.2, Color(accent.r, accent.g, accent.b, alpha).lerp(GrimUI.C_GOLD_BRIGHT, 0.3))


func _draw_edges() -> void:
	var avail_snapshot := _available
	for from_id in GameData.EDGES:
		var p1 := _point_for(from_id)
		for to_id in GameData.EDGES[from_id]:
			var p2 := _point_for(to_id)
			var to_cleared := run.cleared.has(to_id)
			var from_active: bool = String(from_id) == run.current_node or (String(from_id) == "start" and run.current_node == "start")
			var is_avail: bool = avail_snapshot.has(String(to_id)) and from_active
			var dirv := (p2 - p1)
			var dist := dirv.length()
			if dist < 2.0:
				continue
			var dir := dirv / dist
			# Shorten ends so lines tuck beneath the medallions.
			var a := p1 + dir * 30.0
			var b := p2 - dir * 36.0
			if to_cleared:
				draw_line(a, b, Color(0.04, 0.03, 0.045, 0.72), 5.0, true)
				draw_line(a, b, Color(0.82, 0.72, 0.48, 0.72), 2.4, true)
				# little travelled-way markers
				_draw_dots_between(a, b, Color(1.0, 0.9, 0.68, 0.55), 2.6, 18.0)
			elif is_avail:
				var pulse := 0.72 + 0.28 * sin(_time * 3.4)
				draw_line(a, b, Color(0.04, 0.03, 0.04, 0.7), 6.5, true)
				_draw_dashed_line(a, b, Color(1.0, 0.82, 0.45, 0.22 * pulse), 7.0, 13.0, 9.0, 0.0)
				_draw_dashed_line(a, b, Color(1.0, 0.84, 0.48, 0.95 * pulse), 2.6, 13.0, 9.0, 0.0)
				# Travelling light
				var t := fmod(_time * 0.42, 1.0)
				var tp := a.lerp(b, t)
				draw_circle(tp, 9.0, Color(1.0, 0.82, 0.45, 0.16))
				draw_circle(tp, 4.2, Color(1.0, 0.92, 0.72, 0.95))
				# Arrow tip toward destination
				var perp := Vector2(-dir.y, dir.x)
				var tip := b
				draw_colored_polygon(PackedVector2Array([tip + dir * 9.0, tip - dir * 5.0 + perp * 6.0, tip - dir * 5.0 - perp * 6.0]), Color(1.0, 0.86, 0.55, 0.9 * pulse))
			else:
				_draw_dots_between(a, b, Color(0.035, 0.028, 0.04, 0.66), 5.0, 20.0)
				_draw_dots_between(a, b, Color(0.96, 0.88, 0.72, 0.56), 2.3, 20.0)


func _draw_dots_between(a: Vector2, b: Vector2, color: Color, radius: float, spacing: float) -> void:
	var dist := a.distance_to(b)
	if dist < 1.0:
		return
	var count := int(dist / spacing)
	for i in range(0, count + 1):
		var t := (float(i) + 0.5) / float(count + 1)
		draw_circle(a.lerp(b, t), radius, color)


func _draw_dashed_line(a: Vector2, b: Vector2, color: Color, width: float, dash: float, gap: float, offset: float) -> void:
	var dist := a.distance_to(b)
	if dist < 1.0:
		return
	var dir := (b - a) / dist
	var pos := -fposmod(offset, dash + gap)
	while pos < dist:
		var s := maxf(0.0, pos)
		var e := minf(dist, pos + dash)
		if e > s:
			draw_line(a + dir * s, a + dir * e, color, width, true)
		pos += dash + gap
