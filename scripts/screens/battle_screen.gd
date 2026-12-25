class_name BattleScreen
extends Control
## The dueling table: an 8x8 match-3 sigil board with Oathlines, hero abilities,
## enemy AI and all RPG combat state.

signal battle_finished(result: Dictionary)
signal help_requested

const MAX_AETHER := 10
const PLAYER := BoardLogic.PLAYER
const ENEMY := BoardLogic.ENEMY

var run: RunState
var node_id := ""
var node_data: Dictionary = {}
var enemy: Dictionary = {}
var act: Dictionary = {}
var hero: Dictionary = {}
var logic: BoardLogic
var _ai_rng := RandomNumberGenerator.new()

# --- Combat state ---------------------------------------------------------
var player_hp := 0
var player_max_hp := 0
var player_block := 0
var player_aether := 0
var player_weak := 0
var player_poison := 0
var enemy_hp := 0
var enemy_max_hp := 0
var enemy_block := 0
var enemy_vuln := 0
var enemy_weak := 0
var enemy_poison := 0
var enemy_special_in := 0
var turn := PLAYER
var busy := true
var battle_over := false
var _ending := false
var turns_this_battle := 0
var oathlines_this_battle := 0
var next_oath_bonus := 0
var next_oath_extra := 0
var first_oath_done := false
var iron_rose_used := false
var _potion_used_this_turn := false
var _swap_animating := false
var _hint_swap: Array = []
var _float_lane := 0

# --- UI references --------------------------------------------------------
var _board_view: BoardView
var _fx_layer: Control
var _player_bar: StatBar
var _enemy_bar: StatBar
var _player_block_label: Label
var _enemy_block_label: Label
var _player_block_pill: PanelContainer
var _enemy_block_pill: PanelContainer
var _player_status_box: HFlowContainer
var _enemy_status_box: HFlowContainer
var _aether_meter: AetherMeter
var _ability_buttons: Array[AbilityButton] = []
var _potion_btn: Button
var _help_btn: Button
var _sound_btn: Button
var _forfeit_btn: Button
var _banner_panel: PanelContainer
var _banner_title: Label
var _banner_sub: Label
var _special_countdown: Label
var _special_panel: PanelContainer
var _enemy_flash: ColorRect
var _hero_flash: ColorRect
var _oath_summary_label: Label
var _relic_flow: HFlowContainer
var _player_panel: PanelContainer
var _enemy_panel: PanelContainer


func _init(p_run: RunState, p_node_id: String) -> void:
	run = p_run
	node_id = p_node_id


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	node_data = GameData.NODES[node_id]
	enemy = GameData.ENEMIES[String(node_data.enemy)]
	act = GameData.ACTS[clampi(int(enemy.act), 0, 2)]
	hero = GameData.HEROES[run.hero_id]
	logic = BoardLogic.new()
	_ai_rng.randomize()

	player_max_hp = run.max_hp
	player_hp = clampi(run.hp, 1, player_max_hp)
	player_aether = int(hero.aether_start)
	enemy_max_hp = int(enemy.max_hp)
	enemy_hp = enemy_max_hp
	enemy_special_in = int(enemy.special_every)
	if run.has_relic("hunters_ledger"):
		enemy_vuln = 2

	var accent: Color = enemy.accent
	var bg_path := String(act.bg)
	var ash_colors: Array[Color] = [Color("#ffb65c"), Color("#ff8a3c"), Color("#f4d28a")]
	if int(enemy.act) == 1:
		ash_colors = [Color("#8fe0c0"), Color("#c8e59a"), Color("#e7d59a")]
	elif int(enemy.act) == 2:
		ash_colors = [Color("#ff9a5c"), Color("#8fe08a"), Color("#ffd27a")]
	add_child(Backdrop.new().setup(bg_path, 0.56, 0.93, 0.93, 0.34, 1.03, Vector2(0.5, 0.46)))
	var embers := EmberField.new(24, true, 2.8, ash_colors)
	add_child(embers)

	_build_top_strip()
	_build_player_panel()
	_build_center()
	_build_enemy_panel()

	_fx_layer = Control.new()
	_fx_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_fx_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_fx_layer)

	_update_ui()
	Audio.play_music("boss" if String(enemy.kind) == "boss" else "battle")
	modulate.a = 0.0
	var tw := create_tween()
	tw.tween_property(self, "modulate:a", 1.0, 0.35).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_begin_battle.call_deferred()


func _begin_battle() -> void:
	_start_player_turn()


# =========================================================================
#  UI CONSTRUCTION
# =========================================================================

func _panel_style(accent: Color, alpha: float = 0.56) -> StyleBoxFlat:
	return GrimUI.make_style(Color(0.05, 0.04, 0.058, 0.955), GrimUI.with_alpha(accent, alpha), 1, 5, 0, 0, true)


func _add_corner_overlay(panel: PanelContainer, accent: Color) -> void:
	var ov := Control.new()
	ov.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(ov)
	ov.draw.connect(func():
		GrimUI.draw_corner_brackets(ov, Rect2(Vector2.ZERO, ov.size).grow(-5.0), GrimUI.with_alpha(accent, 0.8), 18.0, 2.0)
		GrimUI.draw_diamond(ov, Vector2(ov.size.x * 0.5, 4.0), 3.5, GrimUI.with_alpha(accent, 0.75))
	)
	ov.resized.connect(ov.queue_redraw)


func _build_top_strip() -> void:
	var strip := Panel.new()
	strip.anchor_right = 1.0
	strip.offset_bottom = 64.0
	strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := GrimUI.make_style(Color(0.026, 0.02, 0.03, 0.92), GrimUI.with_alpha(GrimUI.C_GOLD, 0.36), 0, 0)
	sb.border_width_bottom = 1
	strip.add_theme_stylebox_override("panel", sb)
	add_child(strip)

	var act_lbl := GrimUI.label("%s  ·  %s" % [String(act.roman).to_upper(), String(act.name).to_upper()], 12, act.accent.lerp(GrimUI.C_GOLD_BRIGHT, 0.35), "eyebrow")
	act_lbl.anchor_right = 1.0
	act_lbl.offset_left = 24
	act_lbl.offset_right = -440
	act_lbl.offset_top = 8
	act_lbl.offset_bottom = 26
	act_lbl.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.8))
	act_lbl.add_theme_constant_override("shadow_offset_y", 2)
	add_child(act_lbl)
	var loc_lbl := GrimUI.label("%s  —  %s" % [String(node_data.label), String(enemy.name)], 18, GrimUI.C_PARCHMENT, "heading")
	loc_lbl.anchor_right = 1.0
	loc_lbl.offset_left = 24
	loc_lbl.offset_right = -440
	loc_lbl.offset_top = 26
	loc_lbl.offset_bottom = 54
	loc_lbl.clip_text = true
	loc_lbl.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.8))
	loc_lbl.add_theme_constant_override("shadow_offset_y", 2)
	add_child(loc_lbl)

	var btn_row := HBoxContainer.new()
	btn_row.anchor_left = 1.0
	btn_row.anchor_right = 1.0
	btn_row.offset_left = -420
	btn_row.offset_right = -20
	btn_row.offset_top = 13
	btn_row.offset_bottom = 51
	btn_row.alignment = BoxContainer.ALIGNMENT_END
	btn_row.add_theme_constant_override("separation", 8)
	add_child(btn_row)
	_help_btn = GrimUI.make_button("HELP  [H]", "secondary", 13, true)
	_help_btn.set_meta("compact", true)
	_help_btn.focus_mode = Control.FOCUS_NONE
	_help_btn.custom_minimum_size = Vector2(0, 36)
	_help_btn.pressed.connect(func():
		if _can_act():
			help_requested.emit()
	)
	btn_row.add_child(_help_btn)
	_sound_btn = GrimUI.make_button(_sound_text(), "secondary", 13, true)
	_sound_btn.set_meta("compact", true)
	_sound_btn.focus_mode = Control.FOCUS_NONE
	_sound_btn.custom_minimum_size = Vector2(0, 36)
	_sound_btn.pressed.connect(_toggle_sound)
	btn_row.add_child(_sound_btn)
	_forfeit_btn = GrimUI.make_button("FORFEIT", "danger", 13, true)
	_forfeit_btn.set_meta("compact", true)
	_forfeit_btn.focus_mode = Control.FOCUS_NONE
	_forfeit_btn.custom_minimum_size = Vector2(0, 36)
	_forfeit_btn.pressed.connect(_on_forfeit_pressed)
	btn_row.add_child(_forfeit_btn)


func _sound_text() -> String:
	return "SOUND OFF" if Audio.muted else "SOUND ON"


func _toggle_sound() -> void:
	Audio.toggle_mute()
	if _sound_btn:
		_sound_btn.text = _sound_text()


func _make_block_pill(blue: Color) -> Array:
	var p := PanelContainer.new()
	var sb := GrimUI.make_style(Color(0.035, 0.048, 0.07, 0.92), GrimUI.with_alpha(blue, 0.45), 1, 4, 8, 3)
	p.add_theme_stylebox_override("panel", sb)
	p.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.tooltip_text = "Block absorbs incoming damage, then expires at the start of that side's next turn."
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 5)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_child(h)
	var badge := SigilBadge.new("shield", blue, 23.0, Color(0.045, 0.06, 0.085, 0.95), GrimUI.with_alpha(blue, 0.7))
	badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(badge)
	var l := GrimUI.label("0", 18, blue.lerp(GrimUI.C_PARCHMENT, 0.35), "heading")
	l.custom_minimum_size = Vector2(20, 0)
	h.add_child(l)
	return [p, l]


func _build_player_panel() -> void:
	var accent: Color = hero.accent
	_player_panel = PanelContainer.new()
	_player_panel.anchor_bottom = 1.0
	_player_panel.offset_left = 20.0
	_player_panel.offset_right = 378.0
	_player_panel.offset_top = 76.0
	_player_panel.offset_bottom = -22.0
	_player_panel.add_theme_stylebox_override("panel", _panel_style(accent))
	add_child(_player_panel)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 16)
	margin.add_theme_constant_override("margin_right", 16)
	margin.add_theme_constant_override("margin_top", 14)
	margin.add_theme_constant_override("margin_bottom", 14)
	_player_panel.add_child(margin)
	_add_corner_overlay(_player_panel, accent)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 7)
	margin.add_child(v)

	# Header: portrait + identity
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 11)
	v.add_child(head)
	var pframe := PanelContainer.new()
	pframe.custom_minimum_size = Vector2(100, 124)
	pframe.add_theme_stylebox_override("panel", GrimUI.make_style(Color(0.028, 0.022, 0.034, 1.0), GrimUI.with_alpha(accent, 0.9), 2, 3, 3, 3))
	pframe.mouse_filter = Control.MOUSE_FILTER_IGNORE
	head.add_child(pframe)
	var ptex := TextureRect.new()
	ptex.texture = GrimUI.load_tex(String(hero.portrait))
	ptex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ptex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	ptex.clip_contents = true
	ptex.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pframe.add_child(ptex)
	_hero_flash = ColorRect.new()
	_hero_flash.color = Color(1.0, 0.3, 0.2, 0.0)
	_hero_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pframe.add_child(_hero_flash)

	var info := VBoxContainer.new()
	info.add_theme_constant_override("separation", -2)
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(info)
	var role := GrimUI.label(String(hero.role).to_upper(), 9.2, accent.lerp(GrimUI.C_GOLD_BRIGHT, 0.3), "label")
	role.clip_text = true
	info.add_child(role)
	var nh_size := 20
	var nh_w := GrimUI.font("heading").get_string_size(String(hero.name), HORIZONTAL_ALIGNMENT_LEFT, -1, nh_size).x
	if nh_w > 212.0:
		nh_size = maxi(14, int(floor(float(nh_size) * 212.0 / nh_w)))
	var name_l := GrimUI.label(String(hero.name), nh_size, GrimUI.C_PARCHMENT, "heading")
	name_l.clip_text = true
	GrimUI.shadowed(name_l, Color(0, 0, 0, 0.65), 2)
	info.add_child(name_l)
	var epi := GrimUI.label("%s  ·  LV %d" % [String(hero.epithet), run.level], 15, GrimUI.with_alpha(GrimUI.C_TEXT, 0.82), "italic")
	info.add_child(epi)
	var pn := GrimUI.label("PASSIVE  ·  %s" % String(hero.passive_name).to_upper(), 9.5, accent.lerp(GrimUI.C_PARCHMENT, 0.25), "eyebrow")
	info.add_child(pn)
	var pd := GrimUI.wrapped_label(String(hero.passive_desc), 14, GrimUI.with_alpha(GrimUI.C_TEXT, 0.86), "body_medium")
	pd.add_theme_constant_override("line_spacing", -3)
	info.add_child(pd)

	# HP
	_player_bar = StatBar.new(float(player_hp) / float(player_max_hp), Color("#b8483c"), 25.0)
	v.add_child(_player_bar)

	# Block + Aether
	var res_row := HBoxContainer.new()
	res_row.add_theme_constant_override("separation", 8)
	v.add_child(res_row)
	var block_data := _make_block_pill(Color("#8fc0e2"))
	_player_block_pill = block_data[0]
	_player_block_label = block_data[1]
	res_row.add_child(_player_block_pill)
	_aether_meter = AetherMeter.new(player_aether, MAX_AETHER)
	res_row.add_child(_aether_meter)

	# Status chips
	_player_status_box = HFlowContainer.new()
	_player_status_box.add_theme_constant_override("h_separation", 6)
	_player_status_box.add_theme_constant_override("v_separation", 4)
	_player_status_box.custom_minimum_size = Vector2(0, 26)
	_player_status_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(_player_status_box)

	var div := Ornament.new(accent, 0.5, 200.0, 3.5)
	div.custom_minimum_size = Vector2(0, 14)
	div.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_child(div)

	var ab_head := HBoxContainer.new()
	v.add_child(ab_head)
	var ab_title := GrimUI.label("OATH  ABILITIES", 12, accent.lerp(GrimUI.C_GOLD_BRIGHT, 0.3), "eyebrow")
	ab_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ab_head.add_child(ab_title)
	var ab_hint := GrimUI.label("cast any number, then swap", 13, GrimUI.with_alpha(GrimUI.C_MUTED, 0.9), "italic", HORIZONTAL_ALIGNMENT_RIGHT)
	ab_head.add_child(ab_hint)

	for i in hero.abilities.size():
		var ab := AbilityButton.new(i, String(hero.abilities[i]), accent)
		ab.focus_mode = Control.FOCUS_NONE
		ab.pressed.connect(_on_ability_pressed)
		v.add_child(ab)
		_ability_buttons.append(ab)

	# Relics
	var relic_row := HBoxContainer.new()
	relic_row.add_theme_constant_override("separation", 8)
	v.add_child(relic_row)
	var rel_l := GrimUI.label("RELICS", 9.5, GrimUI.with_alpha(GrimUI.C_GOLD, 0.85), "eyebrow")
	rel_l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	relic_row.add_child(rel_l)
	_relic_flow = HFlowContainer.new()
	_relic_flow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_relic_flow.add_theme_constant_override("h_separation", 4)
	_relic_flow.add_theme_constant_override("v_separation", 2)
	_relic_flow.custom_minimum_size = Vector2(0, 30)
	relic_row.add_child(_relic_flow)
	if run.relics.is_empty():
		var none := GrimUI.label("none yet", 13.5, GrimUI.with_alpha(GrimUI.C_MUTED, 0.75), "italic")
		none.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		_relic_flow.add_child(none)
	else:
		for rid in run.relics:
			var rd: Dictionary = GameData.RELICS[rid]
			var rc: Color = GameData.RARITY_COLORS.get(String(rd.rarity), GrimUI.C_GOLD)
			var badge := SigilBadge.new(String(rd.icon), rc.lerp(GrimUI.C_PARCHMENT, 0.3), 28.0, Color(0.05, 0.04, 0.06, 0.95), GrimUI.with_alpha(rc, 0.7))
			badge.tooltip_text = "%s — %s" % [String(rd.name), String(rd.desc)]
			badge.mouse_filter = Control.MOUSE_FILTER_STOP
			_relic_flow.add_child(badge)

	# Oathstrike summary
	var oath_sum := PanelContainer.new()
	oath_sum.add_theme_stylebox_override("panel", GrimUI.make_style(Color(0.034, 0.028, 0.042, 0.82), GrimUI.with_alpha(accent, 0.28), 1, 4, 10, 6))
	oath_sum.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(oath_sum)
	var os_h := HBoxContainer.new()
	os_h.add_theme_constant_override("separation", 8)
	os_h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	oath_sum.add_child(os_h)
	var os_badge := SigilBadge.new("sword", accent.lerp(GrimUI.C_GOLD_BRIGHT, 0.25), 28.0, Color(0.05, 0.04, 0.06, 0.96), GrimUI.with_alpha(accent, 0.65))
	os_badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	os_h.add_child(os_badge)
	var os_v := VBoxContainer.new()
	os_v.add_theme_constant_override("separation", -2)
	os_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	os_v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	os_h.add_child(os_v)
	os_v.add_child(GrimUI.label("YOUR  OATHSTRIKE", 9.5, accent.lerp(GrimUI.C_PARCHMENT, 0.2), "eyebrow"))
	_oath_summary_label = GrimUI.wrapped_label("", 14.5, GrimUI.with_alpha(GrimUI.C_TEXT, 0.9), "body_medium")
	_oath_summary_label.add_theme_constant_override("line_spacing", -2)
	os_v.add_child(_oath_summary_label)

	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(spacer)

	_potion_btn = GrimUI.make_button("DRINK DRAUGHT", "secondary", 14)
	_potion_btn.focus_mode = Control.FOCUS_NONE
	_potion_btn.custom_minimum_size = Vector2(0, 44)
	_potion_btn.pressed.connect(_on_potion_pressed)
	v.add_child(_potion_btn)


func _build_center() -> void:
	var center := VBoxContainer.new()
	center.anchor_right = 1.0
	center.anchor_bottom = 1.0
	center.offset_left = 390.0
	center.offset_right = -390.0
	center.offset_top = 76.0
	center.offset_bottom = -22.0
	center.add_theme_constant_override("separation", 8)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)

	_banner_panel = PanelContainer.new()
	_banner_panel.custom_minimum_size = Vector2(0, 62)
	_banner_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.add_child(_banner_panel)
	var bm := MarginContainer.new()
	bm.add_theme_constant_override("margin_left", 16)
	bm.add_theme_constant_override("margin_right", 16)
	bm.add_theme_constant_override("margin_top", 7)
	bm.add_theme_constant_override("margin_bottom", 6)
	bm.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_banner_panel.add_child(bm)
	var bv := VBoxContainer.new()
	bv.add_theme_constant_override("separation", -2)
	bv.alignment = BoxContainer.ALIGNMENT_CENTER
	bv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bm.add_child(bv)
	_banner_title = GrimUI.label("YOUR TURN", 22, GrimUI.C_GOLD_BRIGHT, "heading", HORIZONTAL_ALIGNMENT_CENTER)
	_banner_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bv.add_child(_banner_title)
	_banner_sub = GrimUI.label("", 14, GrimUI.C_TEXT, "body_medium", HORIZONTAL_ALIGNMENT_CENTER)
	_banner_sub.clip_text = true
	_banner_sub.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bv.add_child(_banner_sub)

	_board_view = BoardView.new()
	_board_view.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_board_view.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	center.add_child(_board_view)
	_board_view.configure(String(hero.emblem), enemy.accent)
	_board_view.bind_logic(logic)
	_board_view.swap_requested.connect(_on_swap_requested)
	_board_view.set_interactive(false)


func _build_enemy_panel() -> void:
	var accent: Color = enemy.accent
	_enemy_panel = PanelContainer.new()
	_enemy_panel.anchor_left = 1.0
	_enemy_panel.anchor_right = 1.0
	_enemy_panel.anchor_bottom = 1.0
	_enemy_panel.offset_left = -378.0
	_enemy_panel.offset_right = -20.0
	_enemy_panel.offset_top = 76.0
	_enemy_panel.offset_bottom = -22.0
	_enemy_panel.add_theme_stylebox_override("panel", _panel_style(accent))
	add_child(_enemy_panel)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 16)
	margin.add_theme_constant_override("margin_right", 16)
	margin.add_theme_constant_override("margin_top", 14)
	margin.add_theme_constant_override("margin_bottom", 14)
	_enemy_panel.add_child(margin)
	_add_corner_overlay(_enemy_panel, accent)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	margin.add_child(v)

	# Portrait
	var pframe := PanelContainer.new()
	pframe.custom_minimum_size = Vector2(0, 204)
	pframe.add_theme_stylebox_override("panel", GrimUI.make_style(Color(0.025, 0.02, 0.03, 1.0), GrimUI.with_alpha(accent, 0.85), 2, 3, 0, 0))
	pframe.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(pframe)
	var tex := TextureRect.new()
	tex.texture = GrimUI.load_tex(String(enemy.portrait))
	tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	tex.clip_contents = true
	tex.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pframe.add_child(tex)
	var grad := Control.new()
	grad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	grad.draw.connect(func():
		GrimUI.draw_vertical_gradient(grad, Rect2(0.0, grad.size.y - 92.0, grad.size.x, 92.0), Color(0.03, 0.024, 0.034, 0.0), Color(0.03, 0.024, 0.034, 0.93), 16)
		GrimUI.draw_corner_brackets(grad, Rect2(Vector2.ZERO, grad.size).grow(-4.0), GrimUI.with_alpha(accent, 0.85), 15.0, 2.0)
	)
	grad.resized.connect(grad.queue_redraw)
	pframe.add_child(grad)
	_enemy_flash = ColorRect.new()
	_enemy_flash.color = Color(1.0, 0.85, 0.5, 0.0)
	_enemy_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pframe.add_child(_enemy_flash)

	# Kicker / name / epithet
	var kind_text := "SWORN ENEMY"
	if String(enemy.kind) == "elite":
		kind_text = "ELITE FOE"
	elif String(enemy.kind) == "boss":
		kind_text = "FINAL BOSS  ·  THE HOLLOW CROWN"
	var kicker := GrimUI.label(kind_text, 11, accent.lerp(GrimUI.C_GOLD_BRIGHT, 0.3), "eyebrow", HORIZONTAL_ALIGNMENT_CENTER)
	v.add_child(kicker)
	var ne_size := 23
	var ne_w := GrimUI.font("heading").get_string_size(String(enemy.name), HORIZONTAL_ALIGNMENT_LEFT, -1, ne_size).x
	if ne_w > 304.0:
		ne_size = maxi(15, int(floor(float(ne_size) * 304.0 / ne_w)))
	var name_l := GrimUI.label(String(enemy.name), ne_size, GrimUI.C_PARCHMENT, "heading", HORIZONTAL_ALIGNMENT_CENTER)
	name_l.clip_text = true
	GrimUI.shadowed(name_l, Color(0, 0, 0, 0.65), 2)
	v.add_child(name_l)
	var epi := GrimUI.label(String(enemy.epithet), 16, accent.lerp(GrimUI.C_PARCHMENT, 0.3), "italic", HORIZONTAL_ALIGNMENT_CENTER)
	v.add_child(epi)

	# HP
	_enemy_bar = StatBar.new(1.0, Color("#a83f38"), 24.0)
	v.add_child(_enemy_bar)

	# Block + statuses
	var stat_row := HBoxContainer.new()
	stat_row.add_theme_constant_override("separation", 7)
	v.add_child(stat_row)
	var block_data := _make_block_pill(Color("#9fc6e4"))
	_enemy_block_pill = block_data[0]
	_enemy_block_label = block_data[1]
	stat_row.add_child(_enemy_block_pill)
	_enemy_status_box = HFlowContainer.new()
	_enemy_status_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_enemy_status_box.add_theme_constant_override("h_separation", 5)
	_enemy_status_box.add_theme_constant_override("v_separation", 3)
	_enemy_status_box.custom_minimum_size = Vector2(0, 28)
	_enemy_status_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stat_row.add_child(_enemy_status_box)

	var div := Ornament.new(accent, 0.45, 180.0, 3.5)
	div.custom_minimum_size = Vector2(0, 14)
	div.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_child(div)

	# Oathstrike info
	var oath_box := PanelContainer.new()
	oath_box.add_theme_stylebox_override("panel", GrimUI.make_style(Color(0.036, 0.03, 0.044, 0.82), GrimUI.with_alpha(accent, 0.3), 1, 4, 10, 8))
	oath_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(oath_box)
	var oh := HBoxContainer.new()
	oh.add_theme_constant_override("separation", 9)
	oh.mouse_filter = Control.MOUSE_FILTER_IGNORE
	oath_box.add_child(oh)
	var o_badge := SigilBadge.new("enemycrest", accent.lerp(Color("#cfe2be"), 0.45), 34.0, Color(0.05, 0.042, 0.055, 0.96), GrimUI.with_alpha(accent, 0.7))
	o_badge.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	oh.add_child(o_badge)
	var ov := VBoxContainer.new()
	ov.add_theme_constant_override("separation", 0)
	ov.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ov.mouse_filter = Control.MOUSE_FILTER_IGNORE
	oh.add_child(ov)
	ov.add_child(GrimUI.label("THEIR  OATHSTRIKE", 10.5, accent.lerp(GrimUI.C_PARCHMENT, 0.2), "eyebrow"))
	var oath_desc := GameData.enemy_oath_text(enemy) + " Every enemy Oathline triggers it."
	var od := GrimUI.wrapped_label(oath_desc, 15, GrimUI.with_alpha(GrimUI.C_TEXT, 0.94), "body_medium")
	od.add_theme_constant_override("line_spacing", -2)
	ov.add_child(od)

	# Special
	_special_panel = PanelContainer.new()
	_special_panel.add_theme_stylebox_override("panel", GrimUI.make_style(Color(0.045, 0.03, 0.036, 0.86), GrimUI.with_alpha(Color("#c56a52"), 0.5), 1, 4, 10, 8))
	_special_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(_special_panel)
	var sv := VBoxContainer.new()
	sv.add_theme_constant_override("separation", 1)
	sv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_special_panel.add_child(sv)
	var sh := HBoxContainer.new()
	sh.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sv.add_child(sh)
	var st := GrimUI.label("SPECIAL  ·  %s" % String(enemy.special_name).to_upper(), 10.5, Color("#f0b093"), "eyebrow")
	st.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sh.add_child(st)
	_special_countdown = GrimUI.label("IN 3 TURNS", 11, Color("#f0c27a"), "eyebrow", HORIZONTAL_ALIGNMENT_RIGHT)
	sh.add_child(_special_countdown)
	var sdesc := GrimUI.wrapped_label(String(enemy.special_desc) + " Resolves at the start of the enemy turn.", 15, GrimUI.with_alpha(GrimUI.C_TEXT, 0.94), "body_medium")
	sdesc.add_theme_constant_override("line_spacing", -2)
	sv.add_child(sdesc)

	# Field notes (lore)
	var lore_box := PanelContainer.new()
	lore_box.add_theme_stylebox_override("panel", GrimUI.make_style(Color(0.034, 0.028, 0.042, 0.76), GrimUI.with_alpha(accent, 0.2), 1, 4, 11, 8))
	lore_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(lore_box)
	var lv := VBoxContainer.new()
	lv.add_theme_constant_override("separation", 0)
	lv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lore_box.add_child(lv)
	lv.add_child(GrimUI.label("FIELD  NOTES", 10, GrimUI.with_alpha(GrimUI.C_GOLD, 0.9), "eyebrow"))
	var lore_l := GrimUI.wrapped_label(String(GameData.ENEMY_LORE.get(String(enemy.id), "")), 15.5, GrimUI.with_alpha(GrimUI.C_TEXT, 0.9), "italic")
	lore_l.add_theme_constant_override("line_spacing", -1)
	lv.add_child(lore_l)

	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(spacer)

	# Spoils
	var spoils := PanelContainer.new()
	spoils.add_theme_stylebox_override("panel", GrimUI.make_style(Color(0.032, 0.026, 0.04, 0.82), GrimUI.with_alpha(GrimUI.C_GOLD, 0.25), 1, 4, 10, 6))
	spoils.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(spoils)
	var sp_h := HBoxContainer.new()
	sp_h.alignment = BoxContainer.ALIGNMENT_CENTER
	sp_h.add_theme_constant_override("separation", 7)
	sp_h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	spoils.add_child(sp_h)
	sp_h.add_child(GrimUI.label("SPOILS", 10, GrimUI.with_alpha(GrimUI.C_MUTED, 0.9), "eyebrow"))
	sp_h.add_child(SigilBadge.new("coin", Color("#f0c869"), 22.0, Color(0.05, 0.04, 0.06, 0.95), GrimUI.with_alpha(Color("#f0c869"), 0.6)))
	sp_h.add_child(GrimUI.label("%d gold" % int(enemy.gold), 15, Color("#e9c27a"), "body_bold"))
	var dot := GrimUI.label("·", 15, GrimUI.with_alpha(GrimUI.C_MUTED, 0.6), "body_bold")
	sp_h.add_child(dot)
	sp_h.add_child(SigilBadge.new("seal", Color("#8fc8e8"), 22.0, Color(0.05, 0.04, 0.06, 0.95), GrimUI.with_alpha(Color("#8fc8e8"), 0.6)))
	sp_h.add_child(GrimUI.label("%d XP" % int(enemy.xp), 15, Color("#a9d4ea"), "body_bold"))


# =========================================================================
#  UI REFRESH
# =========================================================================

func _can_act() -> bool:
	return turn == PLAYER and not busy and not battle_over and not _ending and not _swap_animating


func _status_chip(text: String, color: Color) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", GrimUI.make_style(Color(color.r * 0.16, color.g * 0.16, color.b * 0.16, 0.92), GrimUI.with_alpha(color, 0.55), 1, 3, 7, 2))
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var l := GrimUI.label(text, 10.5, color.lerp(GrimUI.C_PARCHMENT, 0.35), "eyebrow")
	p.add_child(l)
	return p


func _fill_status_box(box: HFlowContainer, chips: Array) -> void:
	for ch in box.get_children():
		box.remove_child(ch)
		ch.queue_free()
	if chips.is_empty():
		var none := GrimUI.label("No afflictions", 13.5, GrimUI.with_alpha(GrimUI.C_MUTED, 0.75), "italic")
		none.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		box.add_child(none)
		return
	for c in chips:
		box.add_child(_status_chip(String(c[0]), c[1]))


func _update_ui() -> void:
	if _player_bar == null:
		return
	var can_act := _can_act()
	_player_bar.set_values(float(player_hp) / float(maxi(1, player_max_hp)), "%d / %d HP" % [player_hp, player_max_hp])
	_enemy_bar.set_values(float(enemy_hp) / float(maxi(1, enemy_max_hp)), "%d / %d HP" % [enemy_hp, enemy_max_hp])
	_player_block_label.text = str(player_block)
	_player_block_label.add_theme_color_override("font_color", Color("#a9d1ee").lerp(GrimUI.C_PARCHMENT, 0.35) if player_block > 0 else Color(0.48, 0.54, 0.6, 0.65))
	_enemy_block_label.text = str(enemy_block)
	_enemy_block_label.add_theme_color_override("font_color", Color("#a9d1ee").lerp(GrimUI.C_PARCHMENT, 0.35) if enemy_block > 0 else Color(0.48, 0.54, 0.6, 0.65))
	_player_block_pill.add_theme_stylebox_override("panel", GrimUI.make_style(Color(0.035, 0.048, 0.07, 0.92), GrimUI.with_alpha(Color("#8fc0e2"), 0.65 if player_block > 0 else 0.25), 1, 4, 8, 3))
	_enemy_block_pill.add_theme_stylebox_override("panel", GrimUI.make_style(Color(0.035, 0.048, 0.07, 0.92), GrimUI.with_alpha(Color("#9fc6e4"), 0.65 if enemy_block > 0 else 0.25), 1, 4, 8, 3))
	_aether_meter.set_value(player_aether)

	# Oathstrike summary
	if _oath_summary_label:
		var obase := run.oath_base()
		if run.has_relic("ember_sigil"):
			obase += 2
		var otxt := "%d damage%s. Each trigger grants +1 Aether." % [obase, ", ignoring Block" if String(hero.id) == "ranger" else ""]
		if next_oath_bonus > 0:
			otxt += "  Next Oathstrike +%d damage." % next_oath_bonus
		if next_oath_extra > 0:
			otxt += "  Next Oathstrike +%d trigger%s." % [next_oath_extra, ("" if next_oath_extra == 1 else "s")]
		_oath_summary_label.text = otxt

	# Player statuses
	var p_chips: Array = []
	if player_weak > 0:
		p_chips.append(["WEAK  %d" % player_weak, Color("#bf9fe8")])
	if player_poison > 0:
		p_chips.append(["BLIGHT  %d" % player_poison, Color("#8fd05c")])
	_fill_status_box(_player_status_box, p_chips)
	# Enemy statuses
	var e_chips: Array = []
	if enemy_vuln > 0:
		e_chips.append(["VULNERABLE  %d" % enemy_vuln, Color("#ff9a6a")])
	if enemy_weak > 0:
		e_chips.append(["WEAK  %d" % enemy_weak, Color("#bf9fe8")])
	if enemy_poison > 0:
		e_chips.append(["BLIGHT  %d" % enemy_poison, Color("#8fd05c")])
	_fill_status_box(_enemy_status_box, e_chips)

	# Abilities
	for i in _ability_buttons.size():
		var ab_id := String(hero.abilities[i])
		var cost := int(GameData.ABILITIES[ab_id].cost)
		_ability_buttons[i].set_enabled(can_act and player_aether >= cost)

	# Potion
	var potion_ok := can_act and run.potions > 0 and not _potion_used_this_turn and player_hp < player_max_hp
	if _potion_used_this_turn and can_act:
		_potion_btn.text = "DRAUGHT TAKEN THIS TURN"
	elif run.potions <= 0:
		_potion_btn.text = "NO HEALING DRAUGHTS LEFT"
	elif can_act and player_hp >= player_max_hp:
		_potion_btn.text = "HEALING DRAUGHT  ·  HP FULL"
	else:
		_potion_btn.text = "DRINK DRAUGHT  ·  +%d HP  ·  %d LEFT  [P]" % [GameData.POTION_HEAL, run.potions]
	_potion_btn.disabled = not potion_ok
	_potion_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if potion_ok else Control.CURSOR_ARROW

	# Top buttons
	_help_btn.disabled = not can_act
	_help_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if can_act else Control.CURSOR_ARROW
	_forfeit_btn.disabled = not can_act
	_forfeit_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if can_act else Control.CURSOR_ARROW
	if _sound_btn:
		_sound_btn.text = _sound_text()

	# Special countdown
	if _special_countdown:
		if enemy_special_in <= 0:
			_special_countdown.text = "UNLEASHING!"
			_special_countdown.add_theme_color_override("font_color", Color("#ff8b70"))
		elif enemy_special_in == 1:
			_special_countdown.text = "NEXT TURN"
			_special_countdown.add_theme_color_override("font_color", Color("#ff9a7c"))
		else:
			_special_countdown.text = "IN %d TURNS" % enemy_special_in
			_special_countdown.add_theme_color_override("font_color", Color("#f0c27a"))
		var danger := enemy_special_in <= 1
		_special_panel.add_theme_stylebox_override("panel", GrimUI.make_style(Color(0.05, 0.03, 0.034, 0.9), GrimUI.with_alpha(Color("#e0705a") if danger else Color("#c56a52"), 0.75 if danger else 0.45), 1, 4, 10, 8))

	# Board
	_board_view.set_interactive(can_act)
	if can_act:
		_refresh_hints()
	else:
		_board_view.set_hints([])


func _refresh_hints() -> void:
	if logic == null:
		return
	if _hint_swap.is_empty():
		var hint: Array = BattleAI.choose_swap(logic, 1)
		if hint.is_empty():
			var all := logic.valid_swaps()
			if not all.is_empty():
				hint = all[0]
		_hint_swap = hint
	if _hint_swap.is_empty():
		_board_view.set_hints([])
	else:
		_board_view.set_hints([_hint_swap])


func _set_banner(title: String, sub: String, kind: int = 0) -> void:
	if _banner_panel == null:
		return
	var accent := GrimUI.C_GOLD
	if kind == 1:
		accent = enemy.accent
	elif kind == 2:
		accent = Color("#f3d28c")
	_banner_panel.add_theme_stylebox_override("panel", GrimUI.make_style(Color(0.042, 0.033, 0.048, 0.94), GrimUI.with_alpha(accent, 0.62), 1, 4, 0, 0, true))
	_banner_title.text = title
	_banner_title.add_theme_color_override("font_color", accent.lerp(GrimUI.C_PARCHMENT, 0.32))
	_banner_sub.text = sub
	_banner_sub.add_theme_color_override("font_color", GrimUI.with_alpha(GrimUI.C_TEXT, 0.94))


func _flash_rect(rect: ColorRect, color: Color) -> void:
	if rect == null:
		return
	rect.color = Color(color.r, color.g, color.b, 0.45)
	var tw := create_tween()
	tw.tween_property(rect, "color", Color(color.r, color.g, color.b, 0.0), 0.42).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


func _hero_anchor() -> Vector2:
	return Vector2(90.0, 148.0)


func _enemy_anchor() -> Vector2:
	return Vector2(size.x - 36.0 - 163.0, 76.0 + 125.0)


func _float(text: String, color: Color, anchor: Vector2, font_size: int = 28, kind: String = "heading", drift: float = 62.0) -> void:
	if _fx_layer == null:
		return
	var l := GrimUI.label(text, font_size, color, kind, HORIZONTAL_ALIGNMENT_CENTER)
	l.add_theme_color_override("font_outline_color", Color(0.03, 0.02, 0.03, 0.96))
	l.add_theme_constant_override("outline_size", 8)
	GrimUI.shadowed(l, Color(0, 0, 0, 0.75), 3)
	var lanes: Array[float] = [-84.0, 84.0, -42.0, 42.0, 0.0]
	var lane_idx := _float_lane % lanes.size()
	_float_lane += 1
	var xoff: float = lanes[lane_idx]
	if anchor.x < 300.0:
		xoff = (float(lane_idx % 3) - 1.0) * 18.0
	l.size = Vector2(440, font_size + 24)
	l.position = anchor - Vector2(220, 18) + Vector2(xoff + randf_range(-7.0, 7.0), randf_range(-5.0, 5.0))
	_fx_layer.add_child(l)
	var tw := create_tween().set_parallel(true)
	tw.tween_property(l, "position:y", l.position.y - drift, 1.0).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(l, "modulate:a", 0.0, 0.45).set_delay(0.6)
	tw.chain().tween_callback(l.queue_free)


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds, false).timeout


# =========================================================================
#  COMBAT MATH & EFFECTS
# =========================================================================

func _show_enemy_hit(res: Dictionary, big: bool = false) -> void:
	var dealt := int(res.dealt)
	var blocked := int(res.blocked)
	if dealt > 0:
		_float("-%d" % dealt, Color("#ffb066"), _enemy_anchor(), 36 if big else 28)
	if blocked > 0:
		_float("Blocked %d" % blocked, Color("#a9c6da"), _enemy_anchor() + Vector2(0.0, 30.0 if dealt > 0 else 0.0), 17, "label", 40.0)
	if dealt == 0 and blocked == 0:
		_float("WARDED", Color("#a9c6da"), _enemy_anchor(), 22)


func _show_player_hit(res: Dictionary, big: bool = false) -> void:
	var dealt := int(res.dealt)
	var blocked := int(res.blocked)
	if dealt > 0:
		_float("-%d" % dealt, Color("#ff7a63"), _hero_anchor(), 34 if big else 28)
	if blocked > 0:
		_float("Blocked %d" % blocked, Color("#a9c6da"), _hero_anchor() + Vector2(0.0, 30.0 if dealt > 0 else 0.0), 17, "label", 40.0)
	if dealt == 0 and blocked == 0:
		_float("WARDED", Color("#a9c6da"), _hero_anchor(), 22)


func _deal_to_enemy(base: int, opts: Dictionary = {}) -> Dictionary:
	var mult := 1.0
	if player_weak > 0:
		mult *= 0.75
	if enemy_vuln > 0:
		mult *= 1.5
	var raw := int(round(float(base) * mult))
	raw = maxi(0, raw)
	var ignore_block: bool = bool(opts.get("ignore_block", false))
	var blocked := 0
	if not ignore_block and enemy_block > 0:
		blocked = mini(enemy_block, raw)
		enemy_block -= blocked
	var dealt := raw - blocked
	enemy_hp = maxi(0, enemy_hp - dealt)
	return {"raw": raw, "blocked": blocked, "dealt": dealt}


func _try_iron_rose() -> bool:
	if player_hp <= 0 and run.has_relic("iron_rose") and not iron_rose_used:
		iron_rose_used = true
		player_hp = 1
		player_block += 8
		_float("IRON ROSE", Color("#f4cf87"), _hero_anchor() + Vector2(0.0, -36.0), 24)
		_float("+1 HP  ·  +8 BLOCK", Color("#a9d6ae"), _hero_anchor() + Vector2(0.0, 36.0), 17, "label")
		return true
	return false


func _deal_to_player(base: int, opts: Dictionary = {}) -> Dictionary:
	var mult := 1.0
	if enemy_weak > 0:
		mult *= 0.75
	var raw := int(round(float(base) * mult))
	raw = maxi(0, raw)
	var pierce: bool = bool(opts.get("pierce", false))
	var blocked := 0
	if not pierce and player_block > 0:
		blocked = mini(player_block, raw)
		player_block -= blocked
	var dealt := raw - blocked
	player_hp = maxi(0, player_hp - dealt)
	if player_hp <= 0:
		_try_iron_rose()
	return {"raw": raw, "blocked": blocked, "dealt": dealt}


func _gain_player_block(amount: int) -> void:
	player_block += maxi(0, amount)


func _heal_player(amount: int) -> int:
	var before := player_hp
	player_hp = mini(player_max_hp, player_hp + maxi(0, amount))
	return player_hp - before


func _apply_player_oath(triggers: int, chain: int) -> void:
	var count := triggers
	var bonus_note := ""
	if count > 0 and run.has_relic("twin_fangs") and not first_oath_done:
		first_oath_done = true
		count += 1
		bonus_note = "  Twin Fangs!"
	if count > 0 and next_oath_extra > 0:
		count += next_oath_extra
		next_oath_extra = 0
	var total_dealt := 0
	var total_blocked := 0
	var total_block_gain := 0
	var total_heal := 0
	var first := true
	for i in count:
		var base := run.oath_base()
		if run.has_relic("ember_sigil"):
			base += 2
		if run.has_relic("executioners_hood") and enemy_hp <= int(float(enemy_max_hp) * 0.35):
			base += 3
		if first and next_oath_bonus > 0:
			base += next_oath_bonus
			next_oath_bonus = 0
		first = false
		var ignore_block := String(hero.id) == "ranger"
		var res := _deal_to_enemy(base, {"ignore_block": ignore_block})
		total_dealt += int(res.dealt)
		total_blocked += int(res.blocked)
		player_aether = mini(MAX_AETHER, player_aether + 1 + (1 if run.has_relic("raven_feather") else 0))
		if String(hero.id) == "knight":
			player_block += 3
			total_block_gain += 3
		if run.has_relic("blighted_chalice"):
			var h := _heal_player(2)
			total_heal += h
		if enemy_hp <= 0:
			break
	oathlines_this_battle += count
	run.oathlines_total += count

	_show_enemy_hit({"dealt": total_dealt, "blocked": total_blocked}, true)
	if total_block_gain > 0:
		_float("+%d BLOCK" % total_block_gain, Color("#9fc6df"), _hero_anchor() + Vector2(0.0, -6.0), 20, "label")
	if total_heal > 0:
		_float("+%d HP" % total_heal, Color("#9fe37a"), _hero_anchor() + Vector2(0.0, 28.0), 20, "label")
	_flash_rect(_enemy_flash, Color(1.0, 0.82, 0.45))
	_board_view.shake(5.0 + minf(float(count), 3.0) * 1.8, 0.3)
	Audio.sfx("match_player", -2.0)
	var title := "OATHSTRIKE"
	if count > 1:
		title += "  ×%d" % count
	if chain > 1:
		title += "  ·  CHAIN %d" % chain
	var bits: Array[String] = []
	if total_dealt > 0:
		bits.append("%d damage" % total_dealt)
	if total_blocked > 0:
		bits.append("%d blocked" % total_blocked)
	if total_block_gain > 0:
		bits.append("+%d Block" % total_block_gain)
	if total_heal > 0:
		bits.append("+%d HP" % total_heal)
	bits.append("+%d Aether" % count)
	_set_banner(title + "!", "  ·  ".join(bits) + bonus_note, 0)


func _apply_enemy_oath(triggers: int, chain: int) -> void:
	var total_dealt := 0
	var total_blocked := 0
	var total_block := 0
	var total_heal := 0
	var total_thorns := 0
	for i in triggers:
		var res := _deal_to_player(int(enemy.oath_dmg))
		total_dealt += int(res.dealt)
		total_blocked += int(res.blocked)
		var ob := int(enemy.oath_block)
		if ob > 0:
			enemy_block += ob
			total_block += ob
		var oh := int(enemy.oath_heal)
		if oh > 0 and enemy_hp > 0:
			var h := mini(oh, enemy_max_hp - enemy_hp)
			enemy_hp += h
			total_heal += h
		if int(enemy.oath_poison) > 0:
			player_poison += int(enemy.oath_poison)
		if int(enemy.oath_weak) > 0:
			player_weak = mini(6, player_weak + int(enemy.oath_weak))
		if run.has_relic("thorned_gauntlet") and enemy_hp > 0:
			enemy_hp = maxi(0, enemy_hp - 3)
			total_thorns += 3
		if player_hp <= 0 or enemy_hp <= 0:
			break

	_show_player_hit({"dealt": total_dealt, "blocked": total_blocked}, true)
	if total_block > 0:
		_float("+%d BLOCK" % total_block, Color("#9fc6df"), _enemy_anchor() + Vector2(0.0, -4.0), 20, "label")
	if total_heal > 0:
		_float("+%d HP" % total_heal, Color("#9fe37a"), _enemy_anchor() + Vector2(0.0, 28.0), 20, "label")
	if total_thorns > 0:
		_float("THORNS  -%d" % total_thorns, Color("#c7a6ef"), _enemy_anchor() + Vector2(0.0, 54.0), 18, "label")
	if int(enemy.oath_poison) > 0:
		_float("BLIGHT +%d" % int(enemy.oath_poison), Color("#9fe06a"), _hero_anchor() + Vector2(0.0, 34.0), 18, "label")
	_flash_rect(_hero_flash, Color(1.0, 0.3, 0.2))
	_board_view.shake(7.0 + minf(float(triggers), 3.0) * 1.8, 0.34)
	Audio.sfx("match_enemy", -2.0)
	var title := "ENEMY OATHSTRIKE"
	if triggers > 1:
		title += "  ×%d" % triggers
	if chain > 1:
		title += "  ·  CHAIN %d" % chain
	var bits: Array[String] = []
	if total_dealt > 0:
		bits.append("%d damage" % total_dealt)
	if total_blocked > 0:
		bits.append("%d blocked" % total_blocked)
	if total_block > 0:
		bits.append("+%d Block" % total_block)
	if total_heal > 0:
		bits.append("+%d HP" % total_heal)
	if int(enemy.oath_poison) > 0:
		bits.append("Blight +%d" % int(enemy.oath_poison))
	if total_thorns > 0:
		bits.append("Thorns %d" % total_thorns)
	_set_banner(title + "!", "%s's sigils answer  ·  %s" % [String(enemy.name).to_upper(), "  ·  ".join(bits)], 1)


# =========================================================================
#  PLAYER ACTIONS
# =========================================================================

func _on_ability_pressed(index: int) -> void:
	_cast_ability(index)


func _cast_ability(index: int) -> void:
	if not _can_act():
		return
	if index < 0 or index >= hero.abilities.size():
		return
	var ab_id := String(hero.abilities[index])
	var ab: Dictionary = GameData.ABILITIES[ab_id]
	var cost := int(ab.cost)
	if player_aether < cost:
		Audio.sfx("error", -10.0)
		_set_banner("NOT ENOUGH AETHER", "Each Oathstrike trigger restores 1 Aether. Complete a line to cast again.", 0)
		return
	player_aether -= cost
	var wick := run.has_relic("witchfire_wick")
	var spell_bonus := (2 if String(hero.id) == "sorcerer" else 0) + (2 if wick else 0)
	var heal_bonus := 2 if wick else 0
	var msg := ""
	match ab_id:
		"shield_bash":
			var res := _deal_to_enemy(6)
			_gain_player_block(8)
			_show_enemy_hit(res)
			_float("+8 BLOCK", Color("#9fc6df"), _hero_anchor() + Vector2(0.0, 28.0), 20, "label")
			_flash_rect(_enemy_flash, Color(1.0, 0.82, 0.5))
			Audio.sfx("block", -3.0)
			if int(res.dealt) > 0:
				Audio.sfx("hit", -9.0)
			msg = "Shield Bash — %d damage, +8 Block." % int(res.dealt)
		"lay_on_hands":
			var healed := _heal_player(14 + heal_bonus)
			if healed > 0:
				_float("+%d HP" % healed, Color("#9fe37a"), _hero_anchor(), 30)
			Audio.sfx("heal", -3.0)
			msg = "Lay on Hands — restored %d HP." % healed
		"iron_vow":
			_gain_player_block(12)
			next_oath_bonus += 6
			_float("+12 BLOCK", Color("#9fc6df"), _hero_anchor(), 26)
			_float("OATH +6", Color("#ffd98a"), _hero_anchor() + Vector2(0.0, 30.0), 18, "label")
			Audio.sfx("block", -4.0)
			msg = "Iron Vow — +12 Block. Your next Oathstrike deals +6 damage."
		"pinning_shot":
			var res := _deal_to_enemy(8)
			enemy_weak = mini(6, enemy_weak + 2)
			_gain_player_block(6)
			_show_enemy_hit(res)
			_float("WEAK +2", Color("#c7a6ef"), _enemy_anchor() + Vector2(0.0, 32.0), 18, "label")
			_float("+6 BLOCK", Color("#9fc6df"), _hero_anchor() + Vector2(0.0, 28.0), 19, "label")
			_flash_rect(_enemy_flash, Color(1.0, 0.82, 0.5))
			Audio.sfx("hit", -5.0)
			Audio.sfx("spell", -13.0)
			msg = "Pinning Shot — %d damage, +6 Block, Weak for 2 turns." % int(res.dealt)
		"hunters_mark":
			enemy_vuln = mini(8, enemy_vuln + 2)
			_float("VULNERABLE +2", Color("#ff9a6a"), _enemy_anchor(), 24)
			_flash_rect(_enemy_flash, Color(1.0, 0.5, 0.3))
			Audio.sfx("spell", -4.0)
			msg = "Hunter's Mark — Vulnerable for 2 turns. Incoming damage +50%."
		"volley":
			next_oath_extra += 1
			_float("VOLLEY", Color("#f4d68e"), _hero_anchor(), 26)
			_float("Next Oathstrike +1 trigger", Color("#e9dcc4"), _hero_anchor() + Vector2(0.0, 30.0), 16, "label")
			Audio.sfx("spell", -5.0)
			msg = "Volley — your next Oathstrike triggers one extra time."
		"arcane_bolt":
			var res := _deal_to_enemy(8 + spell_bonus)
			_show_enemy_hit(res)
			_flash_rect(_enemy_flash, Color(1.0, 0.72, 0.4))
			Audio.sfx("spell", -3.0)
			Audio.sfx("hit", -9.0)
			msg = "Arcane Bolt — %d damage." % int(res.dealt)
		"siphon_flame":
			var res := _deal_to_enemy(4 + spell_bonus)
			var healed := _heal_player(4 + heal_bonus)
			_show_enemy_hit(res)
			if healed > 0:
				_float("+%d HP" % healed, Color("#9fe37a"), _hero_anchor(), 26)
			_flash_rect(_enemy_flash, Color(1.0, 0.62, 0.35))
			Audio.sfx("spell", -3.0)
			Audio.sfx("heal", -11.0)
			msg = "Siphon Flame — %d damage, restored %d HP." % [int(res.dealt), healed]
		"pyre_of_judgement":
			var res := _deal_to_enemy(12 + spell_bonus)
			enemy_vuln = mini(8, enemy_vuln + 2)
			_show_enemy_hit(res, true)
			_float("VULNERABLE +2", Color("#ff9a6a"), _enemy_anchor() + Vector2(0.0, 34.0), 18, "label")
			_flash_rect(_enemy_flash, Color(1.0, 0.55, 0.3))
			_board_view.shake(4.0, 0.25)
			Audio.sfx("spell", -2.0)
			Audio.sfx("hit", -7.0)
			msg = "Pyre of Judgement — %d damage, Vulnerable for 2 turns." % int(res.dealt)
		_:
			msg = "The spell fizzles."
	if index < _ability_buttons.size():
		_ability_buttons[index].flash()
	_set_banner("YOUR MOVE", msg, 0)
	_update_ui()
	if enemy_hp <= 0:
		_finish_victory()


func _on_potion_pressed() -> void:
	_drink_potion()


func _drink_potion() -> void:
	if not _can_act():
		return
	if run.potions <= 0 or _potion_used_this_turn or player_hp >= player_max_hp:
		Audio.sfx("error", -10.0)
		return
	run.potions -= 1
	_potion_used_this_turn = true
	var healed := _heal_player(GameData.POTION_HEAL)
	Audio.sfx("potion", -3.0)
	_float("+%d HP" % healed, Color("#9fe37a"), _hero_anchor(), 32)
	_set_banner("HEALING DRAUGHT", "You drink deep and restore %d HP.  (%d draught%s left.)" % [healed, run.potions, "" if run.potions == 1 else "s"], 0)
	_update_ui()


func _on_swap_requested(a: Vector2i, b: Vector2i) -> void:
	if not _can_act():
		return
	if not logic.is_valid_swap(a, b):
		_reject_swap(a, b)
		return
	_play_player_swap(a, b)


func _reject_swap(a: Vector2i, b: Vector2i) -> void:
	if _swap_animating or busy or battle_over:
		return
	_swap_animating = true
	_update_ui()
	_set_banner("NO OATHLINE", "A swap must line up three matching sigils. Try the gold-marked pair.", 0)
	await _board_view.animate_swap(a, b, false)
	if not is_inside_tree():
		return
	_swap_animating = false
	_update_ui()
	if _can_act():
		_set_banner("YOUR TURN", "That swap made no line. Cast an ability or try another pair.", 0)


func _on_forfeit_pressed() -> void:
	if not _can_act():
		return
	_finish_defeat(true)


func _play_player_swap(a: Vector2i, b: Vector2i) -> void:
	if busy or battle_over:
		return
	busy = true
	turns_this_battle += 1
	run.turns_taken += 1
	_hint_swap.clear()
	_update_ui()
	Audio.sfx("drop", -4.0)
	if not logic.swap_cells(a, b):
		busy = false
		_update_ui()
		return
	await _board_view.animate_swap(a, b, true)
	if not is_inside_tree():
		return
	await _resolve_board(PLAYER)
	if battle_over or not is_inside_tree():
		return
	# End of player turn: decay Weak
	if player_weak > 0:
		player_weak -= 1
	turn = ENEMY
	busy = true
	_update_ui()
	await _wait(0.34)
	if battle_over or not is_inside_tree():
		return
	await _run_enemy_turn()


# =========================================================================
#  BOARD RESOLUTION
# =========================================================================

func _resolve_board(actor: int) -> void:
	var chain := 0
	while not battle_over:
		var runs := logic.find_matches()
		if runs.is_empty():
			break
		chain += 1
		var triggers := 0
		for run in runs:
			triggers += int(run.triggers)
		if actor == PLAYER:
			var line_title := "OATHLINE!"
			if chain > 1:
				line_title = "CHAIN  ×%d!" % chain
			_set_banner(line_title, "The sigils align. Your Oathstrike answers.", 0)
		else:
			var foe_title := "ENEMY OATHLINE!"
			if chain > 1:
				foe_title = "ENEMY CHAIN  ×%d!" % chain
			_set_banner(foe_title, "The iron sigils align. The Hollow answers.", 1)
		await _board_view.flash_matches(runs, 0.30)
		if not is_inside_tree():
			return
		if actor == PLAYER:
			_apply_player_oath(triggers, chain)
		else:
			_apply_enemy_oath(triggers, chain)
		_update_ui()
		if enemy_hp <= 0:
			_finish_victory()
			return
		if player_hp <= 0:
			_finish_defeat(false)
			return
		await _wait(0.22)
		if not is_inside_tree():
			return
		var cells := logic.unique_match_cells(runs)
		logic.remove_cells(cells)
		await _board_view.clear_cells(cells)
		if not is_inside_tree():
			return
		logic.apply_gravity()
		logic.fill_empty()
		await _board_view.animate_settle()
		if not is_inside_tree():
			return
		_update_ui()
		if battle_over:
			return
	if battle_over:
		return
	if not logic.has_valid_move():
		await _resolve_reshuffle()


func _resolve_reshuffle() -> void:
	_set_banner("THE SIGILS SHIFT", "No swaps remain. The board reshuffles itself.", 2)
	Audio.sfx("spell", -8.0)
	_board_view.shake(6.0, 0.32)
	_hint_swap.clear()
	logic.reset()
	await _board_view.animate_shuffle()
	if not is_inside_tree():
		return
	_update_ui()


# =========================================================================
#  ENEMY TURN
# =========================================================================

func _start_player_turn() -> void:
	if battle_over or _ending:
		return
	turn = PLAYER
	busy = true
	_potion_used_this_turn = false
	player_block = 0
	if run.has_relic("aegis_shard"):
		_gain_player_block(4)
	var gain := 1 + (1 if run.has_relic("oathkeepers_seal") else 0)
	player_aether = mini(MAX_AETHER, player_aether + gain)
	# Start-of-turn Blight (ignores Block)
	if player_poison > 0:
		var pd := player_poison
		player_poison -= 1
		var res := _deal_to_player(pd, {"pierce": true})
		_float("-%d" % int(res.dealt), Color("#9fe06a"), _hero_anchor(), 28)
		_float("BLIGHT", Color("#9fe06a"), _hero_anchor() + Vector2(0.0, 28.0), 15, "label")
		_flash_rect(_hero_flash, Color(0.5, 0.85, 0.35))
		Audio.sfx("hit", -8.0)
		_update_ui()
		if player_hp <= 0:
			_finish_defeat(false)
			return
		await _wait(0.4)
		if battle_over or not is_inside_tree():
			return
	busy = false
	_hint_swap.clear()
	_update_ui()
	_set_banner("YOUR TURN", "Aether +%d.  Cast abilities, then swap adjacent sigils to match three.  Gold markers: suggested swap." % gain, 0)
	Audio.sfx("turn", -11.0)


func _execute_enemy_special() -> void:
	var sp: Dictionary = enemy.special
	var sp_name := String(enemy.special_name)
	_set_banner(sp_name.to_upper() + "!", "%s unleashes %s — %s" % [String(enemy.name), sp_name, String(enemy.special_desc)], 1)
	Audio.sfx("spell", -2.0)
	_float(sp_name.to_upper(), enemy.accent.lerp(Color.WHITE, 0.25), _enemy_anchor() + Vector2(0.0, -34.0), 23)
	await _wait(0.5)
	if battle_over or not is_inside_tree():
		return
	if sp.has("dmg"):
		var res := _deal_to_player(int(sp.dmg))
		_show_player_hit(res)
		_flash_rect(_hero_flash, Color(1.0, 0.32, 0.22))
		_board_view.shake(5.0, 0.28)
		Audio.sfx("hit", -4.0)
	if sp.has("block"):
		enemy_block += int(sp.block)
		_float("+%d BLOCK" % int(sp.block), Color("#9fc6df"), _enemy_anchor() + Vector2(0.0, 20.0), 19, "label")
		Audio.sfx("block", -8.0)
	if sp.has("heal"):
		var h := mini(int(sp.heal), enemy_max_hp - enemy_hp)
		enemy_hp += h
		if h > 0:
			_float("+%d HP" % h, Color("#9fe37a"), _enemy_anchor() + Vector2(0.0, 40.0), 20, "label")
		Audio.sfx("heal", -8.0)
	if sp.has("poison"):
		player_poison += int(sp.poison)
		_float("BLIGHT +%d" % int(sp.poison), Color("#9fe06a"), _hero_anchor() + Vector2(0.0, 34.0), 19, "label")
	if sp.has("weak"):
		player_weak = mini(6, player_weak + int(sp.weak))
		_float("WEAK +%d" % int(sp.weak), Color("#c7a6ef"), _hero_anchor() + Vector2(0.0, -38.0), 19, "label")
	_update_ui()
	if player_hp <= 0:
		_finish_defeat(false)
		return
	await _wait(0.35)


func _run_enemy_turn() -> void:
	if battle_over or _ending:
		return
	turn = ENEMY
	busy = true
	_hint_swap.clear()
	_update_ui()
	_set_banner("ENEMY TURN", "%s weighs the board..." % String(enemy.name), 1)
	await _wait(0.45)
	if battle_over or not is_inside_tree():
		return
	# Enemy Block expires at the start of its own turn.
	enemy_block = 0
	# Enemy Blight tick
	if enemy_poison > 0:
		var pd := enemy_poison
		enemy_poison -= 1
		enemy_hp = maxi(0, enemy_hp - pd)
		_float("-%d" % pd, Color("#9fe06a"), _enemy_anchor(), 28)
		_float("BLIGHT", Color("#9fe06a"), _enemy_anchor() + Vector2(0.0, 28.0), 15, "label")
		_flash_rect(_enemy_flash, Color(0.55, 0.85, 0.35))
		Audio.sfx("hit", -8.0)
		_update_ui()
		if enemy_hp <= 0:
			_finish_victory()
			return
		await _wait(0.42)
		if battle_over or not is_inside_tree():
			return
	# Special countdown
	enemy_special_in -= 1
	_update_ui()
	if enemy_special_in <= 0:
		enemy_special_in = int(enemy.special_every)
		await _execute_enemy_special()
		if battle_over or not is_inside_tree():
			return
	else:
		await _wait(0.15)
		if battle_over or not is_inside_tree():
			return
	# Think & swap
	await _wait(0.18)
	if battle_over or not is_inside_tree():
		return
	var swap: Array = BattleAI.choose_swap(logic, int(enemy.ai_depth), _ai_rng)
	if swap.is_empty():
		await _resolve_reshuffle()
		if battle_over or not is_inside_tree():
			return
		swap = BattleAI.choose_swap(logic, int(enemy.ai_depth), _ai_rng)
	if swap.is_empty():
		return
	var a: Vector2i = swap[0]
	var b: Vector2i = swap[1]
	_set_banner("ENEMY TURN", "%s swaps two sigils..." % String(enemy.name), 1)
	await _wait(0.2)
	if battle_over or not is_inside_tree():
		return
	Audio.sfx("drop", -6.0)
	logic.swap_cells(a, b)
	await _board_view.animate_swap(a, b, true)
	if not is_inside_tree():
		return
	await _resolve_board(ENEMY)
	if battle_over or not is_inside_tree():
		return
	# End of enemy turn: decay debuffs
	if enemy_vuln > 0:
		enemy_vuln -= 1
	if enemy_weak > 0:
		enemy_weak -= 1
	_update_ui()
	await _wait(0.3)
	if battle_over or not is_inside_tree():
		return
	_start_player_turn()


# =========================================================================
#  END STATES
# =========================================================================

func _finish_victory() -> void:
	if _ending:
		return
	_ending = true
	battle_over = true
	busy = true
	player_hp = maxi(1, player_hp)
	run.hp = player_hp
	_update_ui()
	_set_banner("VICTORY", "%s is broken. The spoils are yours." % String(enemy.name), 2)
	Audio.sfx("victory", -2.0)
	_board_view.shake(4.0, 0.25)
	await _wait(1.15)
	if not is_inside_tree():
		return
	var gold_gain := int(enemy.gold)
	if run.has_relic("gilded_idol"):
		gold_gain = int(round(float(gold_gain) * 1.3))
	battle_finished.emit({
		"victory": true,
		"enemy_name": String(enemy.name),
		"gold": gold_gain,
		"xp": int(enemy.xp),
		"act": int(enemy.act),
		"is_boss": String(enemy.kind) in ["elite", "boss"],
		"turns": turns_this_battle,
		"oathlines": oathlines_this_battle,
		"node_id": node_id,
	})


func _finish_defeat(forfeit: bool) -> void:
	if _ending:
		return
	_ending = true
	battle_over = true
	busy = true
	_update_ui()
	if forfeit:
		_set_banner("YOU YIELD", "You turn from the field. The enemy remains — but your tale is not over.", 1)
	else:
		_set_banner("YOU HAVE FALLEN", "The dark takes its due. Rise, and try again.", 1)
	Audio.stop_music(0.7)
	Audio.sfx("defeat", -2.0)
	await _wait(1.05)
	if not is_inside_tree():
		return
	battle_finished.emit({
		"victory": false,
		"forfeit": forfeit,
		"enemy_name": String(enemy.name),
		"turns": turns_this_battle,
		"node_id": node_id,
		"tip": _defeat_tip(forfeit),
	})


func _defeat_tip(forfeit: bool) -> String:
	if forfeit:
		return "You yielded the field. When you return, use the gold markers as a hint, plan cascades, and spend Aether on abilities before you swap."
	match String(enemy.id):
		"goblin":
			return "Grikk is fragile but sly. Take your Oathline matches before he takes his — each trigger also gives you Aether for Shield Bash and Lay on Hands."
		"ghoul":
			return "Marrow-Eater heals from its Oathlines, so every turn you concede costs you twice. Favor 4- and 5-sigil matches and burst it down with Oathstrikes."
		"orc":
			return "Grulnak gains Block whenever his Oathlines resolve. Use big matches and cascades to outpace his Block, and save Hunter's Mark or Pyre of Judgement for burst turns."
		"cultist":
			return "Sister Mordra's Blight ignores Block and grows every turn. Strike first, keep your Oathlines coming, and do not let the fight drag on."
		"barrow":
			return "The Barrow Knight hides behind Block gained from its Oathlines. Vulnerable and larger Oathstrikes end it faster than chip damage."
		"ogre":
			return "Bolg's Bile Spray stacks Blight fast. Watch the special countdown on the right, race its health down, and drink a draught before Blight stacks too high."
		"adept":
			return "Cinder-Adept Vey unleashes Immolate every second turn. Keep Block up and favor 4- and 5-sigil matches whenever you can."
		"blackguard":
			return "The Blackguard's Dread Decree stacks Weak, dulling your damage. Cast your strongest abilities before Weak piles up, and outpace its Oathlines with cascades."
		"hollowking":
			return "Malrec heals, gains Block and inflicts Weak with every Oathline, and Soul Harvest restores him further. Build chains, mark him Vulnerable, and make every suggested swap count."
	return "Use the gold markers as your hint, plan swaps that set up cascades, and spend Aether before making your move."


# =========================================================================
#  INPUT
# =========================================================================

func _unhandled_key_input(event: InputEvent) -> void:
	if not event.pressed or event.echo:
		return
	if battle_over or _ending:
		return
	if event.keycode == KEY_M:
		_toggle_sound()
		accept_event()
		return
	if event.keycode == KEY_H or event.keycode == KEY_F1:
		if _can_act():
			help_requested.emit()
			accept_event()
		return
	if not _can_act():
		return
	match event.keycode:
		KEY_1, KEY_2, KEY_3, KEY_KP_1, KEY_KP_2, KEY_KP_3:
			var idx := 0
			if event.keycode == KEY_1 or event.keycode == KEY_KP_1:
				idx = 0
			elif event.keycode == KEY_2 or event.keycode == KEY_KP_2:
				idx = 1
			else:
				idx = 2
			_cast_ability(idx)
			accept_event()
		KEY_P:
			_drink_potion()
			accept_event()
		KEY_SPACE, KEY_ENTER, KEY_KP_ENTER:
			_board_view.activate_cursor()
			accept_event()
		KEY_A, KEY_LEFT:
			_move_cursor(Vector2i(-1, 0))
			accept_event()
		KEY_D, KEY_RIGHT:
			_move_cursor(Vector2i(1, 0))
			accept_event()
		KEY_W, KEY_UP:
			_move_cursor(Vector2i(0, -1))
			accept_event()
		KEY_S, KEY_DOWN:
			_move_cursor(Vector2i(0, 1))
			accept_event()
		KEY_ESCAPE:
			_board_view.clear_selection()
			accept_event()


func _move_cursor(delta: Vector2i) -> void:
	if not _can_act():
		return
	_board_view.move_cursor(delta)
