class_name HeroSelectScreen
extends Control
## Pick one of the three Oathbound heroes.

signal hero_chosen(hero_id: String)
signal back_pressed

var _cards: Dictionary = {}
var _order: Array[String] = []
var _selected_id := ""
var _confirm_btn: Button
var _hint: Label
var _confirming := false


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(Backdrop.new().setup("res://assets/art/title_bg.png", 0.72, 0.86, 0.88, 0.34, 1.06, Vector2(0.5, 0.42)))
	add_child(EmberField.new(22, true, 2.4, [Color("#ffb347"), Color("#ff8c42"), Color("#e6c37a")]))

	# Header
	var eyebrow := GrimUI.label("THE  PILGRIMAGE  BEGINS", 14, GrimUI.with_alpha(GrimUI.C_GOLD_BRIGHT, 0.9), "eyebrow_wide", HORIZONTAL_ALIGNMENT_CENTER)
	eyebrow.anchor_right = 1.0
	eyebrow.offset_top = 20
	eyebrow.offset_bottom = 42
	eyebrow.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.8))
	eyebrow.add_theme_constant_override("shadow_offset_y", 2)
	add_child(eyebrow)

	var title := GrimUI.label("CHOOSE YOUR OATHBOUND", 46, Color("#f2d38f"), "display", HORIZONTAL_ALIGNMENT_CENTER)
	title.anchor_right = 1.0
	title.offset_top = 40
	title.offset_bottom = 100
	title.add_theme_color_override("font_outline_color", Color(0.055, 0.035, 0.03, 0.92))
	title.add_theme_constant_override("outline_size", 8)
	GrimUI.shadowed(title, Color(0, 0, 0, 0.7), 4)
	add_child(title)

	var subtitle := GrimUI.label("Three sworn blades, one hollow crown. Your hero shapes how every Oathline strikes.", 19, GrimUI.C_TEXT, "italic", HORIZONTAL_ALIGNMENT_CENTER)
	subtitle.anchor_right = 1.0
	subtitle.offset_top = 98
	subtitle.offset_bottom = 124
	subtitle.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.85))
	subtitle.add_theme_constant_override("shadow_offset_y", 2)
	add_child(subtitle)

	var orn := Ornament.new(GrimUI.C_GOLD, 0.65, 460.0, 4.0)
	orn.anchor_left = 0.5
	orn.anchor_right = 0.5
	orn.offset_left = -230
	orn.offset_right = 230
	orn.offset_top = 120
	orn.offset_bottom = 138
	add_child(orn)

	# Back button
	var back := GrimUI.make_button("BACK", "ghost", 15, true)
	back.position = Vector2(26, 20)
	back.size = Vector2(104, 38)
	back.pressed.connect(func(): back_pressed.emit())
	add_child(back)

	# Cards
	var row := HBoxContainer.new()
	row.anchor_right = 1.0
	row.anchor_bottom = 1.0
	row.offset_left = 54
	row.offset_right = -54
	row.offset_top = 142
	row.offset_bottom = -94
	row.add_theme_constant_override("separation", 24)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(row)
	for id in GameData.HERO_ORDER:
		var card := HeroCard.new(id)
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card.size_flags_vertical = Control.SIZE_EXPAND_FILL
		row.add_child(card)
		card.chosen.connect(_on_card_chosen)
		_cards[id] = card
		_order.append(id)

	# Bottom bar
	_confirm_btn = GrimUI.make_button("CHOOSE YOUR OATHBOUND", "primary", 20)
	_confirm_btn.anchor_left = 0.5
	_confirm_btn.anchor_right = 0.5
	_confirm_btn.anchor_top = 1.0
	_confirm_btn.anchor_bottom = 1.0
	_confirm_btn.offset_left = -250
	_confirm_btn.offset_right = 250
	_confirm_btn.offset_top = -86
	_confirm_btn.offset_bottom = -36
	_confirm_btn.disabled = true
	_confirm_btn.mouse_default_cursor_shape = Control.CURSOR_ARROW
	_confirm_btn.pressed.connect(_on_confirm)
	add_child(_confirm_btn)

	_hint = GrimUI.label("Select a hero to continue  ·  [1] [2] [3] to choose, [Enter] to swear the oath", 15, GrimUI.with_alpha(GrimUI.C_MUTED, 0.85), "italic", HORIZONTAL_ALIGNMENT_CENTER)
	_hint.anchor_left = 0.0
	_hint.anchor_right = 1.0
	_hint.anchor_top = 1.0
	_hint.anchor_bottom = 1.0
	_hint.offset_left = 24
	_hint.offset_right = -24
	_hint.offset_top = -30
	_hint.offset_bottom = -8
	add_child(_hint)

	# Staggered entrance
	modulate.a = 0.0
	var tw := create_tween()
	tw.tween_property(self, "modulate:a", 1.0, 0.3).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	Audio.play_music("title")


func _on_card_chosen(id: String) -> void:
	if _confirming:
		return
	if _selected_id == id:
		return
	_selected_id = id
	Audio.click()
	for cid in _order:
		(_cards[cid] as HeroCard).set_selected(cid == id)
	var hero: Dictionary = GameData.HEROES[id]
	_confirm_btn.disabled = false
	_confirm_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_confirm_btn.text = "SWEAR THE OATH  ·  %s" % String(hero.name).to_upper()
	_hint.text = "%s  —  %s" % [String(hero.passive_name), String(hero.passive_desc)]


func _on_confirm() -> void:
	if _confirming or _selected_id == "":
		if _selected_id == "":
			Audio.sfx("error", -8.0)
		return
	_confirming = true
	Audio.sfx("levelup", -10.0)
	hero_chosen.emit(_selected_id)


func _unhandled_key_input(event: InputEvent) -> void:
	if not event.pressed or event.echo:
		return
	if event.keycode == KEY_1 or event.keycode == KEY_2 or event.keycode == KEY_3:
		var idx := int(event.keycode) - int(KEY_1)
		if idx >= 0 and idx < _order.size():
			_on_card_chosen(_order[idx])
			accept_event()
	elif event.keycode == KEY_ENTER or event.keycode == KEY_KP_ENTER:
		_on_confirm()
		accept_event()
	elif event.keycode == KEY_ESCAPE:
		back_pressed.emit()
		accept_event()
	elif event.keycode == KEY_LEFT or event.keycode == KEY_A:
		var cur := _order.find(_selected_id)
		_on_card_chosen(_order[(cur - 1 + _order.size()) % _order.size()])
		accept_event()
	elif event.keycode == KEY_RIGHT or event.keycode == KEY_D:
		var cur2 := _order.find(_selected_id)
		_on_card_chosen(_order[(cur2 + 1) % _order.size()])
		accept_event()
