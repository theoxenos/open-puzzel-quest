class_name CampScreen
extends Control
## Camp + merchant stop between acts: one free camp boon and a small shop.

signal camp_finished
signal help_requested

var run: RunState
var camp_id := "camp1"
var _stock: Dictionary = {}
var _chosen_action := ""
var _option_cards: Array = []
var _shop_box: VBoxContainer
var _sound_btn: Button
var _break_btn: Button
var _gold_pill_label: Label
var _hero_info: Dictionary = {}
var _leaving := false


class CampOption:
	extends Control
	signal picked(option_id: String)

	var option_id := ""
	var title := ""
	var desc := ""
	var icon_kind := "flame"
	var color := GrimUI.C_GOLD
	var chosen := false
	var disabled := false
	var disabled_text := ""
	var hovered := false
	var _time := 0.0
	var _press := 0.0

	func _init(id: String, p_title: String, p_desc: String, p_icon: String, p_color: Color) -> void:
		option_id = id
		title = p_title
		desc = p_desc
		icon_kind = p_icon
		color = p_color
		custom_minimum_size = Vector2(250, 150)
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		mouse_filter = Control.MOUSE_FILTER_STOP
		focus_mode = Control.FOCUS_ALL

	func _ready() -> void:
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

	func set_state(p_chosen: bool, p_disabled: bool, p_text: String = "") -> void:
		chosen = p_chosen
		disabled = p_disabled
		disabled_text = p_text
		mouse_default_cursor_shape = Control.CURSOR_ARROW if disabled else Control.CURSOR_POINTING_HAND
		queue_redraw()

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
			accept_event()
			if disabled:
				Audio.sfx("error", -10.0)
			else:
				picked.emit(option_id)
		elif event is InputEventKey and event.pressed and (event.keycode == KEY_ENTER or event.keycode == KEY_KP_ENTER or event.keycode == KEY_SPACE):
			accept_event()
			if not disabled:
				picked.emit(option_id)

	func _process(delta: float) -> void:
		_time += delta
		if _press > 0.0:
			_press = maxf(0.0, _press - delta * 4.0)
		if hovered or chosen or not disabled:
			queue_redraw()

	func _draw() -> void:
		var w := size.x
		var h := size.y
		var live := (hovered or chosen) and not disabled
		var alpha := 0.62 if disabled and not chosen else 1.0
		var accent := color if not disabled else Color(0.48, 0.45, 0.42)
		var bg := Color(0.076, 0.062, 0.088, 0.97) if live else Color(0.052, 0.043, 0.062, 0.95)
		if chosen:
			bg = Color(0.10, 0.077, 0.078, 0.98)
		var border := accent.lerp(GrimUI.C_GOLD_BRIGHT, 0.35) if live else accent
		border.a = 0.92 if live else 0.5
		var sb := GrimUI.make_style(Color(bg.r, bg.g, bg.b, bg.a * alpha), border, 2 if chosen else 1, 4, 0, 0, true)
		sb.shadow_size = 20 if chosen else 12
		sb.shadow_color = Color(accent.r * 0.35, accent.g * 0.3, accent.b * 0.25, 0.4) if chosen else Color(0, 0, 0, 0.4)
		sb.shadow_offset = Vector2(0, 6)
		draw_style_box(sb, Rect2(Vector2.ZERO, size))
		GrimUI.draw_corner_brackets(self, Rect2(Vector2.ZERO, size).grow(-4.0), GrimUI.with_alpha(accent, 0.85 * alpha), 16.0, 2.0 if chosen else 1.5)
		# Icon medallion
		var c := Vector2(42.0, 46.0)
		draw_circle(c, 24.0, Color(0.035, 0.028, 0.042, 0.98 * alpha))
		draw_arc(c, 24.0, 0.0, TAU, 32, GrimUI.with_alpha(accent, 0.9 * alpha), 2.0, true)
		GrimSigils.draw_icon(self, c, 13.5, icon_kind, GrimUI.with_alpha(accent.lerp(GrimUI.C_PARCHMENT, 0.25), alpha), Color(0.035, 0.028, 0.042, alpha))
		# Title
		var tf := GrimUI.font("heading")
		draw_string(tf, Vector2(76.0, 43.0), title, HORIZONTAL_ALIGNMENT_LEFT, w - 112.0, 17, GrimUI.with_alpha(GrimUI.C_PARCHMENT.lerp(accent, 0.12), alpha))
		draw_line(Vector2(78.0, 55.0), Vector2(w - 22.0, 55.0), GrimUI.with_alpha(accent, 0.3 * alpha), 1.0)
		# Description
		var df := GrimUI.font("body")
		var dcol := GrimUI.C_TEXT if not disabled else GrimUI.C_MUTED
		draw_multiline_string(df, Vector2(22.0, 82.0), desc, HORIZONTAL_ALIGNMENT_LEFT, w - 44.0, 17, -1, GrimUI.with_alpha(dcol, 0.94 * alpha))
		# Footer
		var ff := GrimUI.font("eyebrow")
		var foot_text := "CHOOSE"
		var foot_col := Color(accent.r, accent.g, accent.b, 0.95)
		if chosen:
			foot_text = "BOON CLAIMED"
			foot_col = Color("#f6d994")
		elif disabled:
			foot_text = disabled_text if disabled_text != "" else "UNAVAILABLE"
			foot_col = Color(0.6, 0.56, 0.52)
		var fw := ff.get_string_size(foot_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x
		draw_string(ff, Vector2(w - 22.0 - fw, h - 17.0), foot_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, foot_col)
		if chosen:
			var sc := Vector2(w - 25.0, 24.0)
			draw_circle(sc, 12.0, Color(0.04, 0.032, 0.045, 0.95))
			draw_circle(sc, 9.5, accent.lerp(GrimUI.C_GOLD_BRIGHT, 0.4))
			GrimSigils.draw_icon(self, sc, 5.5, "check", Color("#1b130c"), Color("#1b130c"))
		elif not disabled:
			GrimUI.draw_diamond(self, Vector2(22.0, h - 21.0), 3.5, Color(accent.r, accent.g, accent.b, 0.8))
		if _press > 0.0:
			draw_rect(Rect2(Vector2.ZERO, size), Color(1, 0.9, 0.65, 0.1 * _press))


func _init(p_run: RunState, p_camp_id: String) -> void:
	run = p_run
	camp_id = p_camp_id


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(Backdrop.new().setup("res://assets/art/camp_bg.png", 0.16, 0.8, 0.88, 0.22, 1.05, Vector2(0.5, 0.55)))
	add_child(EmberField.new(34, true, 3.2, [Color("#ffbf5e"), Color("#ff9338"), Color("#ffd98a")]))
	_ensure_stock()
	_chosen_action = String(run.camp_done.get(camp_id, ""))
	var camp_label := String(GameData.NODES[camp_id].label)
	var is_market := camp_id == "camp2"

	# Header
	var eyebrow := GrimUI.label("A  RESPITE  FROM  THE  ROAD", 14, GrimUI.with_alpha(GrimUI.C_GOLD_BRIGHT, 0.9), "eyebrow_wide", HORIZONTAL_ALIGNMENT_CENTER)
	eyebrow.anchor_right = 1.0
	eyebrow.offset_top = 18
	eyebrow.offset_bottom = 40
	eyebrow.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.85))
	eyebrow.add_theme_constant_override("shadow_offset_y", 2)
	add_child(eyebrow)
	var title := GrimUI.label(camp_label.to_upper(), 48, Color("#f2d18c"), "display", HORIZONTAL_ALIGNMENT_CENTER)
	title.anchor_right = 1.0
	title.offset_top = 36
	title.offset_bottom = 98
	title.add_theme_color_override("font_outline_color", Color(0.06, 0.035, 0.03, 0.92))
	title.add_theme_constant_override("outline_size", 8)
	GrimUI.shadowed(title, Color(0, 0, 0, 0.7), 4)
	add_child(title)
	var sub_text := "A merchant in a beaked mask has pitched his wagon beside your fire. He asks no questions and answers fewer." if not is_market else "The Lantern Market rises from the marsh fog — half stall, half shrine, entirely a trap for coin."
	var subtitle := GrimUI.label(sub_text, 19, GrimUI.C_TEXT, "italic", HORIZONTAL_ALIGNMENT_CENTER)
	subtitle.anchor_right = 1.0
	subtitle.offset_left = 120
	subtitle.offset_right = -120
	subtitle.offset_top = 94
	subtitle.offset_bottom = 120
	subtitle.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.85))
	subtitle.add_theme_constant_override("shadow_offset_y", 2)
	add_child(subtitle)
	var orn := Ornament.new(GrimUI.C_GOLD, 0.65, 460.0, 4.0)
	orn.anchor_left = 0.5
	orn.anchor_right = 0.5
	orn.offset_left = -230
	orn.offset_right = 230
	orn.offset_top = 118
	orn.offset_bottom = 136
	add_child(orn)

	# Top-right buttons
	var top_btns := HBoxContainer.new()
	top_btns.anchor_left = 1.0
	top_btns.anchor_right = 1.0
	top_btns.offset_left = -250
	top_btns.offset_right = -24
	top_btns.offset_top = 22
	top_btns.offset_bottom = 58
	top_btns.alignment = BoxContainer.ALIGNMENT_END
	top_btns.add_theme_constant_override("separation", 8)
	add_child(top_btns)
	var help_btn := GrimUI.make_button("HELP", "secondary", 13, true)
	help_btn.set_meta("compact", true)
	help_btn.pressed.connect(func(): help_requested.emit())
	top_btns.add_child(help_btn)
	_sound_btn = GrimUI.make_button("SOUND ON" if not Audio.muted else "SOUND OFF", "secondary", 13, true)
	_sound_btn.set_meta("compact", true)
	_sound_btn.pressed.connect(func():
		Audio.toggle_mute()
		_sound_btn.text = "SOUND ON" if not Audio.muted else "SOUND OFF"
	)
	top_btns.add_child(_sound_btn)

	# Left column: campfire + merchant
	var left := VBoxContainer.new()
	left.anchor_right = 0.655
	left.anchor_bottom = 1.0
	left.offset_left = 54
	left.offset_right = -12
	left.offset_top = 148
	left.offset_bottom = -40
	left.add_theme_constant_override("separation", 8)
	add_child(left)

	var sec1 := _section_header("THE CAMPFIRE", "Choose one boon before you break camp.", "camp", Color("#f0b45a"))
	left.add_child(sec1)
	var options_row := HBoxContainer.new()
	options_row.add_theme_constant_override("separation", 12)
	options_row.custom_minimum_size = Vector2(0, 150)
	left.add_child(options_row)
	var opt_colors := {"rest": Color("#e08a62"), "train": Color("#e6bd6e"), "meditate": Color("#88b6d8")}
	for opt in GameData.CAMP_OPTIONS:
		var card := CampOption.new(String(opt.id), String(opt.title), String(opt.desc), String(opt.icon), opt_colors.get(String(opt.id), GrimUI.C_GOLD))
		card.picked.connect(_on_camp_option_picked)
		options_row.add_child(card)
		_option_cards.append(card)
	_refresh_option_states()

	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, 2)
	left.add_child(gap)
	var sec2 := _section_header("THE LANTERN MERCHANT", "Spend your gold on relics and provisions.", "merchant", Color("#7fc9c0"))
	left.add_child(sec2)
	_shop_box = VBoxContainer.new()
	_shop_box.add_theme_constant_override("separation", 7)
	_shop_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left.add_child(_shop_box)
	_rebuild_shop()

	# Right column: hero ledger
	var right := PanelContainer.new()
	right.anchor_left = 0.655
	right.anchor_right = 1.0
	right.anchor_bottom = 1.0
	right.offset_left = 14
	right.offset_right = -50
	right.offset_top = 148
	right.offset_bottom = -40
	right.add_theme_stylebox_override("panel", GrimUI.make_style(Color(0.052, 0.042, 0.06, 0.95), Color(0.56, 0.43, 0.25, 0.9), 2, 5, 0, 0, true))
	add_child(right)
	_build_hero_panel(right)


func _ensure_stock() -> void:
	if not run.camp_stock.has(camp_id):
		var rolled := GameData.roll_shop(run.relics, run.rng)
		run.camp_stock[camp_id] = {"relics": rolled.relics, "temper_bought": false}
	_stock = run.camp_stock[camp_id]
	if not _stock.has("relics"):
		_stock["relics"] = []
	if not _stock.has("temper_bought"):
		_stock["temper_bought"] = false


func _section_header(title: String, sub: String, icon_kind: String, color: Color) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 10)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if icon_kind == "merchant":
		var mframe := PanelContainer.new()
		mframe.custom_minimum_size = Vector2(48, 48)
		mframe.add_theme_stylebox_override("panel", GrimUI.make_style(Color(0.035, 0.028, 0.04, 1.0), GrimUI.with_alpha(color, 0.8), 2, 3, 2, 2))
		mframe.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var mtex := TextureRect.new()
		mtex.texture = GrimUI.load_tex("res://assets/art/merchant.png")
		mtex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		mtex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		mtex.clip_contents = true
		mtex.mouse_filter = Control.MOUSE_FILTER_IGNORE
		mframe.add_child(mtex)
		h.add_child(mframe)
	else:
		h.add_child(SigilBadge.new(icon_kind, color, 34.0, Color(0.06, 0.05, 0.07, 0.95), GrimUI.with_alpha(color, 0.65)))
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", -2)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(v)
	v.add_child(GrimUI.label(title, 15, color.lerp(GrimUI.C_GOLD_BRIGHT, 0.35), "eyebrow"))
	var sl := GrimUI.label(sub, 16, GrimUI.with_alpha(GrimUI.C_TEXT, 0.85), "italic")
	v.add_child(sl)
	return h


func _refresh_option_states() -> void:
	for card in _option_cards:
		var opt_id: String = card.option_id
		if _chosen_action == opt_id:
			card.set_state(true, false)
		elif _chosen_action != "":
			card.set_state(false, true, "UNAVAILABLE")
		elif opt_id == "rest" and run.hp >= run.max_hp:
			card.set_state(false, true, "FULL HEALTH")
		else:
			card.set_state(false, false)


func _on_camp_option_picked(opt_id: String) -> void:
	if _chosen_action != "":
		return
	run.camp_done[camp_id] = opt_id
	_chosen_action = opt_id
	match opt_id:
		"rest":
			var healed := run.heal(int(ceil(float(run.max_hp) * 0.35)))
			Audio.sfx("heal", -3.0)
			_toast("The fire does its quiet work.  +%d HP restored." % healed)
		"train":
			run.oath_bonus += 2
			Audio.sfx("levelup", -10.0)
			_toast("You hone your oath until it sings.  Oathstrike +2.")
		"meditate":
			run.max_hp += 6
			run.heal(6)
			Audio.sfx("heal", -4.0)
			_toast("Breath by breath, the ember steadies.  Max HP +6.")
	_refresh_option_states()
	_refresh_hero_panel()


func _toast(text: String) -> void:
	# Small transient banner above the campfire section.
	var lab := GrimUI.label(text, 17, Color("#f6d994"), "italic", HORIZONTAL_ALIGNMENT_CENTER)
	lab.anchor_left = 0.0
	lab.anchor_right = 0.655
	lab.offset_left = 54
	lab.offset_right = -12
	lab.anchor_top = 1.0
	lab.anchor_bottom = 1.0
	lab.offset_top = -86
	lab.offset_bottom = -56
	lab.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	lab.add_theme_constant_override("outline_size", 6)
	add_child(lab)
	lab.modulate.a = 0.0
	var tw := create_tween()
	tw.tween_property(lab, "modulate:a", 1.0, 0.2)
	tw.tween_interval(2.8)
	tw.tween_property(lab, "modulate:a", 0.0, 0.5)
	tw.tween_callback(lab.queue_free)


func _make_shop_row(icon_kind: String, color: Color, title: String, tag: String, desc: String, price: int, btn_text: String, enabled: bool, on_buy: Callable, tip: String = "") -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", GrimUI.make_style(Color(0.058, 0.047, 0.07, 0.92), GrimUI.with_alpha(color, 0.38), 1, 4, 12, 8))
	p.custom_minimum_size = Vector2(0, 72)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 11)
	p.add_child(h)
	var badge := SigilBadge.new(icon_kind, color.lerp(GrimUI.C_PARCHMENT, 0.22), 44.0, Color(0.045, 0.036, 0.054, 0.98), GrimUI.with_alpha(color, 0.7))
	badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(badge)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", -2)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(v)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 8)
	v.add_child(top)
	top.add_child(GrimUI.label(title, 18, GrimUI.C_PARCHMENT, "heading"))
	var tag_l := GrimUI.label(tag, 10.5, color.lerp(GrimUI.C_PARCHMENT, 0.25), "eyebrow")
	tag_l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	top.add_child(tag_l)
	var dl := GrimUI.wrapped_label(desc, 15.5, GrimUI.with_alpha(GrimUI.C_TEXT, 0.9), "body")
	dl.add_theme_constant_override("line_spacing", -2)
	v.add_child(dl)
	var buy := GrimUI.make_button(btn_text, "secondary", 14, true)
	buy.custom_minimum_size = Vector2(118, 38)
	buy.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	buy.disabled = not enabled
	buy.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if enabled else Control.CURSOR_ARROW
	if tip != "":
		buy.tooltip_text = tip
	if enabled:
		buy.pressed.connect(on_buy)
	h.add_child(buy)
	return p


func _rebuild_shop() -> void:
	if _shop_box == null:
		return
	for ch in _shop_box.get_children():
		_shop_box.remove_child(ch)
		ch.queue_free()
	if _gold_pill_label:
		_gold_pill_label.text = GrimUI.num(run.gold)
	var relics: Array = _stock.get("relics", [])
	var row_count := 0
	for rid in relics:
		var rdata: Dictionary = GameData.RELICS[String(rid)]
		var rcol: Color = GameData.RARITY_COLORS.get(String(rdata.rarity), GrimUI.C_GOLD)
		var price := int(rdata.price)
		var afford := run.gold >= price
		var btn_text := "BUY  %d" % price if afford else "NEED %d" % (price - run.gold)
		var rid_copy := String(rid)
		var row := _make_shop_row(String(rdata.icon), rcol, String(rdata.name), String(rdata.rarity).to_upper(), String(rdata.desc), price, btn_text, afford, func(): _buy_relic(rid_copy, price), "Buy %s for %d gold." % [String(rdata.name), price] if afford else "You need %d more gold." % (price - run.gold))
		_shop_box.add_child(row)
		row_count += 1
	# Potion service
	var potion_price := GameData.POTION_PRICE
	var at_cap := run.potions >= run.max_potions
	var potion_afford := run.gold >= potion_price
	var potion_text := "BUY  %d" % potion_price if potion_afford else "NEED %d" % (potion_price - run.gold)
	if at_cap:
		potion_text = "PACK FULL"
	_shop_box.add_child(_make_shop_row("potion", Color("#e08578"), "Healing Draught", "SUPPLY", "Restores 16 HP in battle. Carried: %d / %d.  (Press P in battle.)" % [run.potions, run.max_potions], potion_price, potion_text, not at_cap and potion_afford, func(): _buy_potion(potion_price), "Restores 16 HP in battle." if not at_cap else "Your potion pack is full."))
	row_count += 1
	# Tempered Edge service
	var temper_price := GameData.TEMPER_PRICE
	var temper_bought := bool(_stock.get("temper_bought", false))
	var temper_afford := run.gold >= temper_price
	var temper_text := "BUY  %d" % temper_price if temper_afford else "NEED %d" % (temper_price - run.gold)
	if temper_bought:
		temper_text = "SOLD"
	_shop_box.add_child(_make_shop_row("sword", GrimUI.C_GOLD, "Tempered Edge", "SERVICE", "Permanently gain +1 Oathstrike damage.  (Once per camp.)", temper_price, temper_text, not temper_bought and temper_afford, func(): _buy_temper(temper_price), "Permanently gain +1 Oathstrike damage." if not temper_bought else "Already purchased at this camp."))
	row_count += 1
	if row_count == 0:
		_shop_box.add_child(GrimUI.label("The merchant's shelves are bare.", 17, GrimUI.C_MUTED, "italic"))


func _buy_relic(rid: String, price: int) -> void:
	if not _stock.get("relics", []).has(rid) or not run.spend(price):
		Audio.sfx("error", -8.0)
		return
	run.add_relic(rid)
	_stock["relics"].erase(rid)
	Audio.sfx("coin", -4.0)
	Audio.sfx("spell", -12.0)
	_toast("Acquired %s." % String(GameData.RELICS[rid].name))
	_rebuild_shop()
	_refresh_hero_panel()


func _buy_potion(price: int) -> void:
	if run.potions >= run.max_potions or not run.spend(price):
		Audio.sfx("error", -8.0)
		return
	run.potions += 1
	Audio.sfx("potion", -5.0)
	Audio.sfx("coin", -8.0)
	_toast("A fresh Healing Draught, corked and warm.")
	_rebuild_shop()
	_refresh_hero_panel()


func _buy_temper(price: int) -> void:
	if bool(_stock.get("temper_bought", false)) or not run.spend(price):
		Audio.sfx("error", -8.0)
		return
	_stock["temper_bought"] = true
	run.oath_bonus += 1
	Audio.sfx("coin", -5.0)
	Audio.sfx("block", -6.0)
	_toast("Your weapon drinks the oil and hungers for more.  Oathstrike +1.")
	_rebuild_shop()
	_refresh_hero_panel()


func _build_hero_panel(panel: PanelContainer) -> void:
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 24)
	margin.add_theme_constant_override("margin_right", 24)
	margin.add_theme_constant_override("margin_top", 22)
	margin.add_theme_constant_override("margin_bottom", 22)
	panel.add_child(margin)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	margin.add_child(v)
	var hero: Dictionary = run.hero()
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 10)
	v.add_child(head)
	head.add_child(SigilBadge.new(String(hero.emblem), hero.accent, 40.0, Color(0.06, 0.05, 0.072, 0.96), GrimUI.with_alpha(hero.accent, 0.7)))
	var hv := VBoxContainer.new()
	hv.add_theme_constant_override("separation", -3)
	hv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(hv)
	hv.add_child(GrimUI.label("THE  PILGRIM", 11.5, GrimUI.with_alpha(GrimUI.C_GOLD_BRIGHT, 0.85), "eyebrow"))
	hv.add_child(GrimUI.label(String(hero.name), 25, GrimUI.C_PARCHMENT, "heading"))
	var gold_box := VBoxContainer.new()
	gold_box.add_theme_constant_override("separation", -4)
	gold_box.alignment = BoxContainer.ALIGNMENT_CENTER
	head.add_child(gold_box)
	var gl := GrimUI.label("GOLD", 10.5, GrimUI.with_alpha(GrimUI.C_GOLD, 0.85), "eyebrow", HORIZONTAL_ALIGNMENT_RIGHT)
	gold_box.add_child(gl)
	_gold_pill_label = GrimUI.label(GrimUI.num(run.gold), 24, Color("#f0c869"), "heading", HORIZONTAL_ALIGNMENT_RIGHT)
	gold_box.add_child(_gold_pill_label)

	var portrait_panel := PanelContainer.new()
	portrait_panel.custom_minimum_size = Vector2(0, 228)
	portrait_panel.add_theme_stylebox_override("panel", GrimUI.make_style(Color(0.028, 0.022, 0.034, 1.0), GrimUI.with_alpha(hero.accent, 0.8), 2, 3, 4, 4))
	v.add_child(portrait_panel)
	var ptex := TextureRect.new()
	ptex.texture = GrimUI.load_tex(String(hero.portrait))
	ptex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ptex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	ptex.clip_contents = true
	ptex.mouse_filter = Control.MOUSE_FILTER_IGNORE
	portrait_panel.add_child(ptex)

	# HP bar + label
	var hp_row := HBoxContainer.new()
	hp_row.add_theme_constant_override("separation", 10)
	v.add_child(hp_row)
	var hp_bar := HpLine.new()
	hp_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hp_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hp_row.add_child(hp_bar)
	_hero_info["hp_bar"] = hp_bar
	var hp_l := GrimUI.label("", 17, GrimUI.C_PARCHMENT, "label")
	_hero_info["hp_label"] = hp_l
	hp_row.add_child(hp_l)

	# Mini stats row
	var stats := HBoxContainer.new()
	stats.add_theme_constant_override("separation", 8)
	v.add_child(stats)
	stats.add_child(_mini_stat("sword", "OATHSTRIKE", "", hero.accent, "oath"))
	stats.add_child(_mini_stat("crown", "LEVEL", "", Color("#f0d08a"), "level"))
	stats.add_child(_mini_stat("charm", "RELICS", "", Color("#c9a6e2"), "relics_count"))

	var div := Ornament.new(GrimUI.C_GOLD, 0.4, 180.0, 3.5)
	div.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_child(div)
	v.add_child(GrimUI.label("RELICS  &  OATHS", 11.5, GrimUI.with_alpha(GrimUI.C_GOLD_BRIGHT, 0.85), "eyebrow"))
	var flow := HFlowContainer.new()
	flow.add_theme_constant_override("h_separation", 6)
	flow.add_theme_constant_override("v_separation", 6)
	flow.custom_minimum_size = Vector2(0, 42)
	_hero_info["relic_flow"] = flow
	v.add_child(flow)

	var note_panel := PanelContainer.new()
	note_panel.add_theme_stylebox_override("panel", GrimUI.make_style(Color(0.03, 0.024, 0.036, 0.68), GrimUI.with_alpha(GrimUI.C_GOLD, 0.22), 1, 3, 14, 10))
	v.add_child(note_panel)
	var note := GrimUI.wrapped_label("“The Hollow Crown drinks whatever it is given — oaths, crowns, whole kingdoms. Keep your coin close, pilgrim. Up there, it buys warmer things than bread.”", 17, GrimUI.with_alpha(GrimUI.C_TEXT, 0.9), "italic", HORIZONTAL_ALIGNMENT_CENTER)
	note_panel.add_child(note)

	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(spacer)
	_break_btn = GrimUI.make_button("BREAK CAMP  &  CONTINUE", "primary", 19)
	_break_btn.custom_minimum_size = Vector2(0, 54)
	_break_btn.pressed.connect(_on_break_camp)
	v.add_child(_break_btn)
	var tip := GrimUI.label("Purchases are final. You may leave at any time.", 14, GrimUI.with_alpha(GrimUI.C_MUTED, 0.9), "italic", HORIZONTAL_ALIGNMENT_CENTER)
	v.add_child(tip)
	_refresh_hero_panel()


class HpLine:
	extends Control
	var ratio := 1.0

	func _draw() -> void:
		GrimUI.draw_bar(self, Rect2(Vector2.ZERO, size), ratio, Color("#b8483c"), Color(0.04, 0.032, 0.042, 0.95), GrimUI.with_alpha(GrimUI.C_GOLD, 0.65), 4)


func _mini_stat(icon_kind: String, label_text: String, value_text: String, color: Color, key: String) -> PanelContainer:
	var p := PanelContainer.new()
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	p.add_theme_stylebox_override("panel", GrimUI.make_style(Color(0.035, 0.028, 0.044, 0.82), GrimUI.with_alpha(color, 0.3), 1, 3, 8, 6))
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", -4)
	p.add_child(v)
	v.add_child(GrimUI.label(label_text, 9.5, GrimUI.with_alpha(color.lerp(GrimUI.C_PARCHMENT, 0.25), 0.9), "eyebrow", HORIZONTAL_ALIGNMENT_CENTER))
	var val := GrimUI.label(value_text, 24, GrimUI.C_PARCHMENT, "heading", HORIZONTAL_ALIGNMENT_CENTER)
	v.add_child(val)
	_hero_info[key] = val
	return p


func _refresh_hero_panel() -> void:
	if _hero_info.is_empty():
		return
	var hp_bar: HpLine = _hero_info["hp_bar"]
	hp_bar.ratio = float(run.hp) / float(run.max_hp)
	hp_bar.queue_redraw()
	(_hero_info["hp_label"] as Label).text = "%d / %d" % [run.hp, run.max_hp]
	(_hero_info["oath"] as Label).text = str(run.oath_base())
	(_hero_info["level"] as Label).text = str(run.level)
	(_hero_info["relics_count"] as Label).text = "%d" % run.relics.size()
	var flow: HFlowContainer = _hero_info["relic_flow"]
	for ch in flow.get_children():
		flow.remove_child(ch)
		ch.queue_free()
	if run.relics.is_empty():
		var none := GrimUI.label("No relics yet — the merchant's shelves await.", 16, GrimUI.with_alpha(GrimUI.C_MUTED, 0.9), "italic")
		none.custom_minimum_size = Vector2(0, 36)
		flow.add_child(none)
	else:
		for rid in run.relics:
			var rdata: Dictionary = GameData.RELICS[rid]
			var rcol: Color = GameData.RARITY_COLORS.get(String(rdata.rarity), GrimUI.C_GOLD)
			var badge := SigilBadge.new(String(rdata.icon), rcol.lerp(GrimUI.C_PARCHMENT, 0.3), 36.0, Color(0.05, 0.04, 0.06, 0.95), GrimUI.with_alpha(rcol, 0.7))
			badge.tooltip_text = "%s — %s" % [String(rdata.name), String(rdata.desc)]
			badge.mouse_filter = Control.MOUSE_FILTER_STOP
			flow.add_child(badge)


func _on_break_camp() -> void:
	if _leaving:
		return
	_leaving = true
	if _break_btn:
		_break_btn.disabled = true
	Audio.sfx("turn", -6.0)
	camp_finished.emit()


func _unhandled_key_input(event: InputEvent) -> void:
	if not event.pressed or event.echo or _leaving:
		return
	if event.keycode == KEY_H or event.keycode == KEY_F1:
		if not _leaving:
			help_requested.emit()
			accept_event()
	elif event.keycode == KEY_ESCAPE:
		_on_break_camp()
		accept_event()
