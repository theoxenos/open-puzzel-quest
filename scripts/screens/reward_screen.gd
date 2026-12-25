class_name RewardScreen
extends Control
## Post-battle loot: choose one of three relics / supplies.

signal reward_chosen(option: Dictionary)

var run: RunState
var options: Array = []
var result: Dictionary = {}
var _cards: Array[RewardCard] = []
var _selected := -1
var _claim_btn: Button
var _hint: Label
var _claimed := false


func _init(p_run: RunState, p_options: Array, p_result: Dictionary) -> void:
	run = p_run
	options = p_options
	result = p_result


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var act_idx := int(result.get("act", 0))
	var bg_path := String(GameData.ACTS[clampi(act_idx, 0, 2)].bg)
	add_child(Backdrop.new().setup(bg_path, 0.78, 0.88, 0.92, 0.24, 1.04, Vector2(0.5, 0.45)))
	add_child(EmberField.new(26, true, 3.0, [Color("#ffc66b"), Color("#ff9b4a"), Color("#f6dd9a")]))

	var eyebrow := GrimUI.label("V I C T O R Y", 18, Color("#f5d48c"), "eyebrow_wide", HORIZONTAL_ALIGNMENT_CENTER)
	eyebrow.anchor_right = 1.0
	eyebrow.offset_top = 24
	eyebrow.offset_bottom = 50
	eyebrow.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.85))
	eyebrow.add_theme_constant_override("shadow_offset_y", 2)
	add_child(eyebrow)

	var title := GrimUI.label("SPOILS OF BATTLE", 50, Color("#f2d38f"), "display", HORIZONTAL_ALIGNMENT_CENTER)
	title.anchor_right = 1.0
	title.offset_top = 46
	title.offset_bottom = 112
	title.add_theme_color_override("font_outline_color", Color(0.06, 0.035, 0.03, 0.92))
	title.add_theme_constant_override("outline_size", 8)
	GrimUI.shadowed(title, Color(0, 0, 0, 0.7), 4)
	add_child(title)

	var enemy_name := String(result.get("enemy_name", "Your foe"))
	var sub_text := "%s has fallen. Choose one boon to carry onward." % enemy_name
	if bool(result.get("is_boss", false)):
		sub_text = "%s is broken. The road climbs higher — choose one boon." % enemy_name
	var subtitle := GrimUI.label(sub_text, 20, GrimUI.C_TEXT, "italic", HORIZONTAL_ALIGNMENT_CENTER)
	subtitle.anchor_right = 1.0
	subtitle.offset_top = 110
	subtitle.offset_bottom = 138
	subtitle.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.85))
	subtitle.add_theme_constant_override("shadow_offset_y", 2)
	add_child(subtitle)

	# Summary chips
	var chips := HBoxContainer.new()
	chips.anchor_left = 0.5
	chips.anchor_right = 0.5
	chips.offset_left = -360
	chips.offset_right = 360
	chips.offset_top = 150
	chips.offset_bottom = 192
	chips.alignment = BoxContainer.ALIGNMENT_CENTER
	chips.add_theme_constant_override("separation", 12)
	chips.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(chips)
	chips.add_child(_pill("coin", "GOLD  +%d" % int(result.get("gold", 0)), Color("#f0c869")))
	chips.add_child(_pill("seal", "EXPERIENCE  +%d" % int(result.get("xp", 0)), Color("#8fc8e8")))
	if int(result.get("levels", 0)) > 0:
		chips.add_child(_pill("crown", "LEVEL UP  ·  LEVEL %d" % run.level, Color("#f5d48c")))
	if int(result.get("oathlines", 0)) > 0:
		chips.add_child(_pill("flame", "OATHLINE TRIGGERS  %d" % int(result.get("oathlines", 0)), Color("#f09b58")))

	# Reward cards
	var row := HBoxContainer.new()
	row.anchor_right = 1.0
	row.anchor_bottom = 1.0
	row.offset_left = 164
	row.offset_right = -164
	row.offset_top = 212
	row.offset_bottom = -146
	row.add_theme_constant_override("separation", 24)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(row)
	for i in options.size():
		var opt: Dictionary = options[i]
		var data := {
			"title": opt.get("title", "Boon"),
			"desc": opt.get("desc", ""),
			"icon": opt.get("icon", "flame"),
			"rarity": opt.get("rarity", "common"),
		}
		var badge := "RELIC"
		match String(opt.get("kind", "relic")):
			"potion": badge = "SUPPLY"
			"heal": badge = "SUPPLY"
			"gold": badge = "SUPPLY"
		var card := RewardCard.new().configure(data, i, -1, badge)
		card.picked.connect(_on_card_picked)
		row.add_child(card)
		_cards.append(card)

	_claim_btn = GrimUI.make_button("CHOOSE A BOON", "primary", 20)
	_claim_btn.anchor_left = 0.5
	_claim_btn.anchor_right = 0.5
	_claim_btn.anchor_top = 1.0
	_claim_btn.anchor_bottom = 1.0
	_claim_btn.offset_left = -225
	_claim_btn.offset_right = 225
	_claim_btn.offset_top = -112
	_claim_btn.offset_bottom = -58
	_claim_btn.disabled = true
	_claim_btn.mouse_default_cursor_shape = Control.CURSOR_ARROW
	_claim_btn.pressed.connect(_on_claim)
	add_child(_claim_btn)

	_hint = GrimUI.label("Click a card to inspect it, then claim it  ·  [1] [2] [3] to choose, [Enter] to claim", 15, GrimUI.with_alpha(GrimUI.C_MUTED, 0.9), "italic", HORIZONTAL_ALIGNMENT_CENTER)
	_hint.anchor_left = 0.0
	_hint.anchor_right = 1.0
	_hint.anchor_top = 1.0
	_hint.anchor_bottom = 1.0
	_hint.offset_top = -40
	_hint.offset_bottom = -14
	add_child(_hint)

	modulate.a = 0.0
	var tw := create_tween()
	tw.tween_property(self, "modulate:a", 1.0, 0.35).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	Audio.play_music("map")


func _pill(icon_kind: String, text: String, color: Color) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", GrimUI.make_style(Color(0.055, 0.044, 0.065, 0.93), GrimUI.with_alpha(color, 0.55), 1, 3, 12, 4, true))
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 7)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_child(h)
	h.add_child(SigilBadge.new(icon_kind, color, 26.0, Color(0.065, 0.05, 0.075, 0.95), GrimUI.with_alpha(color, 0.65)))
	var l := GrimUI.label(text, 15, color.lerp(GrimUI.C_PARCHMENT, 0.35), "eyebrow")
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(l)
	return p


func _on_card_picked(idx: int) -> void:
	if _claimed:
		return
	_selected = idx
	Audio.click()
	for i in _cards.size():
		_cards[i].set_selected(i == idx)
	_claim_btn.disabled = false
	_claim_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var title := String(options[idx].get("title", "Boon"))
	_claim_btn.text = "CLAIM  ·  %s" % title.to_upper()
	_hint.text = "Selected: %s" % title


func _on_claim() -> void:
	if _claimed:
		return
	if _selected < 0:
		Audio.sfx("error", -8.0)
		return
	_claimed = true
	Audio.sfx("coin", -5.0)
	reward_chosen.emit(options[_selected])


func _unhandled_key_input(event: InputEvent) -> void:
	if not event.pressed or event.echo or _claimed:
		return
	if event.keycode == KEY_1 or event.keycode == KEY_2 or event.keycode == KEY_3:
		var idx := int(event.keycode) - int(KEY_1)
		if idx < _cards.size():
			_on_card_picked(idx)
			accept_event()
	elif event.keycode == KEY_ENTER or event.keycode == KEY_KP_ENTER:
		_on_claim()
		accept_event()
	elif event.keycode == KEY_LEFT or event.keycode == KEY_A:
		_cycle_selection(-1)
		accept_event()
	elif event.keycode == KEY_RIGHT or event.keycode == KEY_D:
		_cycle_selection(1)
		accept_event()


func _cycle_selection(dir: int) -> void:
	if _cards.is_empty():
		return
	var cur := _selected
	if cur < 0:
		cur = 0 if dir > 0 else _cards.size() - 1
	else:
		cur = (cur + dir + _cards.size()) % _cards.size()
	_on_card_picked(cur)
