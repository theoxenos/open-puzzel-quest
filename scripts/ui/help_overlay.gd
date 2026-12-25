class_name HelpOverlay
extends Control
## Modal rules primer, usable from the title, map and battle screens.

signal closed

var _panel: PanelContainer
var _closing := false


class DiamondChip:
	extends Control
	var color := Color.WHITE
	var radius := 5.0

	func _init(p_color: Color, p_radius: float = 5.0) -> void:
		color = p_color
		radius = p_radius
		custom_minimum_size = Vector2(p_radius * 3.2, p_radius * 3.2)
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		size_flags_vertical = Control.SIZE_SHRINK_CENTER

	func _draw() -> void:
		var c := size * 0.5
		draw_circle(c, radius * 1.5, Color(0.25, 0.19, 0.1, 0.9))
		GrimUI.draw_diamond(self, c, radius, color)


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	z_index = 50
	var dim := ColorRect.new()
	dim.color = Color(0.015, 0.012, 0.018, 0.84)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(dim)

	_panel = PanelContainer.new()
	_panel.anchor_left = 0.5
	_panel.anchor_right = 0.5
	_panel.anchor_top = 0.5
	_panel.anchor_bottom = 0.5
	_panel.offset_left = -580
	_panel.offset_right = 580
	_panel.offset_top = -372
	_panel.offset_bottom = 372
	_panel.add_theme_stylebox_override("panel", GrimUI.make_style(Color(0.058, 0.047, 0.068, 0.985), Color(0.58, 0.44, 0.25, 0.95), 2, 5, 0, 0, true))
	add_child(_panel)

	var ornament_layer := Panel.new()
	ornament_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	ornament_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ornament_layer.draw.connect(func():
		GrimUI.draw_corner_brackets(ornament_layer, Rect2(Vector2.ZERO, ornament_layer.size).grow(-8.0), GrimUI.with_alpha(GrimUI.C_GOLD, 0.8), 26.0, 2.0)
	)
	ornament_layer.resized.connect(ornament_layer.queue_redraw)
	_panel.add_child(ornament_layer)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 38)
	margin.add_theme_constant_override("margin_right", 38)
	margin.add_theme_constant_override("margin_top", 28)
	margin.add_theme_constant_override("margin_bottom", 24)
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.add_child(margin)

	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 10)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_child(root)

	# Header
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 12)
	root.add_child(header)
	var title_box := VBoxContainer.new()
	title_box.add_theme_constant_override("separation", -2)
	title_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	header.add_child(title_box)
	title_box.add_child(GrimUI.label("THE PILGRIM'S PRIMER", 13, GrimUI.with_alpha(GrimUI.C_GOLD_BRIGHT, 0.9), "eyebrow"))
	var title_row := HBoxContainer.new()
	title_row.add_theme_constant_override("separation", 14)
	title_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	title_box.add_child(title_row)
	title_row.add_child(GrimUI.label("HOW TO PLAY", 40, Color("#f0cf8a"), "display"))
	var close_btn := GrimUI.make_button("CLOSE  [ESC]", "secondary", 14, true)
	close_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	close_btn.pressed.connect(_close)
	header.add_child(close_btn)

	var div := Ornament.new(GrimUI.C_GOLD, 0.55, 300.0, 4.0)
	div.custom_minimum_size = Vector2(0, 16)
	div.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root.add_child(div)

	# Columns
	var cols := HBoxContainer.new()
	cols.size_flags_vertical = Control.SIZE_EXPAND_FILL
	cols.add_theme_constant_override("separation", 34)
	cols.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(cols)
	var left := VBoxContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left.add_theme_constant_override("separation", 11)
	left.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cols.add_child(left)
	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right.add_theme_constant_override("separation", 11)
	right.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cols.add_child(right)

	var sep := ColorRect.new()
	sep.color = GrimUI.with_alpha(GrimUI.C_GOLD, 0.22)
	sep.custom_minimum_size = Vector2(1, 0)
	sep.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cols.add_child(sep)
	cols.move_child(sep, 1)

	left.add_child(_section("THE DUEL", "war", "You and your foe take turns dropping tokens into a 7×6 board. Connect four of your own tokens — across, down or diagonally — to complete an Oathline and unleash your Oathstrike. Break the enemy's Oathlines before they break you, and reduce their HP to zero to win.", GrimUI.C_GOLD))
	left.add_child(_section("OATHLINES SHATTER", "shatter", "Completed lines glow, strike, then shatter. Their tokens leave the board and everything above falls — which can trigger chain reactions for either side. A run of five counts as two triggers, six as three. Your drop can start a chain; so can the enemy's.", Color("#e07a4a")))
	left.add_child(_section("AETHER & ABILITIES", "spark", "Gain 1 Aether each turn (Oathkeeper's Seal grants one more). Every one of your Oathstrike triggers also grants 1 Aether. Spend it on your three hero abilities at any time during your turn — then drop a token to end it. You may cast several abilities in one turn if you can pay.", Color("#7fc9e8")))
	left.add_child(_section("BLOCK, WEAK & MORE", "shield", "Block absorbs damage and expires at the start of your next turn. Weak lowers outgoing damage by 25%. Vulnerable raises incoming damage by 50%. Blight deals its value at the start of your turn, ignores Block, then drops by 1. Casting an ability does not end your turn.", Color("#9fb4cf")))

	right.add_child(_section("YOUR TURN AT A GLANCE", "turn", "Cast abilities (optional), then drop a token into any non-full column. If your drop completes an Oathline, it resolves immediately. Then the enemy takes their turn: their special ability counts down, they drop a token, and their Oathlines resolve.", GrimUI.C_GOLD))
	right.add_child(_legend_block())
	right.add_child(_section("READING THE BOARD", "eye", "Gold diamonds over a column mark a winning drop for you this turn. Red diamonds mark a column where the enemy could complete an Oathline next turn. Use them to spot threats — or to build a double threat the enemy cannot block.", Color("#c9a2e0")))
	right.add_child(_section("CONTROLS", "keys", "Mouse: hover a column and click to drop; click an ability to cast it. Keys: A/D or Left/Right select a column · Space/Enter drops · 1, 2, 3 cast abilities · P drinks a potion · H opens this primer · M toggles sound · Esc closes dialogs.", Color("#a9b6c4")))

	var footer := HBoxContainer.new()
	footer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(footer)
	var tip_icon := SigilBadge.new("flame", GrimUI.C_GOLD, 24.0)
	footer.add_child(tip_icon)
	var tip := GrimUI.label("Tip: Hovering a column shows exactly where your token will land. A fallen hero may always retry the battle — the pilgrimage remembers your camp.", 15, GrimUI.with_alpha(GrimUI.C_MUTED, 0.95), "italic")
	tip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	footer.add_child(tip)

	# Animate in.
	modulate.a = 0.0
	_panel.scale = Vector2(0.97, 0.97)
	_panel.pivot_offset = Vector2(580, 372)
	var tw := create_tween().set_parallel(true)
	tw.tween_property(self, "modulate:a", 1.0, 0.18)
	tw.tween_property(_panel, "scale", Vector2.ONE, 0.2).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _icon_for(kind: String) -> String:
	match kind:
		"war": return "crossed_swords"
		"shatter": return "flame"
		"spark": return "aether"
		"shield": return "shield"
		"turn": return "sword"
		"eye": return "eye"
		"keys": return "arrow"
	return "charm"


func _section(title: String, icon_kind: String, body: String, color: Color) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 2)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 8)
	head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(head)
	var badge := SigilBadge.new(_icon_for(icon_kind), color, 26.0, Color(0.06, 0.05, 0.07, 0.95), GrimUI.with_alpha(color, 0.65))
	badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(badge)
	var tl := GrimUI.label(title, 14, color.lerp(GrimUI.C_PARCHMENT, 0.35), "eyebrow")
	tl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(tl)
	var bl := GrimUI.wrapped_label(body, 16, GrimUI.C_TEXT, "body")
	bl.add_theme_constant_override("line_spacing", -2)
	v.add_child(bl)
	return v


func _legend_block() -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 4)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 8)
	head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(head)
	var badge := SigilBadge.new("crown", GrimUI.C_GOLD, 26.0)
	head.add_child(badge)
	head.add_child(GrimUI.label("THE BOARD AT A GLANCE", 14, GrimUI.C_GOLD_BRIGHT, "eyebrow"))

	var row1 := HBoxContainer.new()
	row1.add_theme_constant_override("separation", 8)
	row1.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(row1)
	var you := SigilBadge.new("knight", Color("#f0c070"), 28.0, Color(0.35, 0.17, 0.1, 1.0), GrimUI.C_GOLD_BRIGHT)
	row1.add_child(you)
	row1.add_child(GrimUI.label("Your coin (gold, round)", 15, GrimUI.C_PARCHMENT, "label"))
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(10, 0)
	gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row1.add_child(gap)
	var foe := SigilBadge.new("enemycrest", Color("#bcd9a8"), 28.0, Color(0.07, 0.08, 0.085, 1.0), Color("#6c9a4f"))
	row1.add_child(foe)
	row1.add_child(GrimUI.label("Foe's ironstone (black, octagonal)", 15, GrimUI.C_PARCHMENT, "label"))

	var row2 := HBoxContainer.new()
	row2.add_theme_constant_override("separation", 8)
	row2.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(row2)
	var chip_h := HBoxContainer.new()
	chip_h.add_theme_constant_override("separation", 6)
	chip_h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row2.add_child(chip_h)
	chip_h.add_child(DiamondChip.new(Color("#ffd985"), 5.5))
	var hl := GrimUI.label("Gold diamond: your Oathline-ready column", 15, GrimUI.C_TEXT, "body_medium")
	hl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	chip_h.add_child(hl)

	var row3 := HBoxContainer.new()
	row3.add_theme_constant_override("separation", 8)
	row3.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(row3)
	var chip_d := HBoxContainer.new()
	chip_d.add_theme_constant_override("separation", 6)
	chip_d.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row3.add_child(chip_d)
	chip_d.add_child(DiamondChip.new(Color("#ff6a52"), 5.5))
	var dl := GrimUI.label("Red diamond: enemy could strike here next turn", 15, GrimUI.C_TEXT, "body_medium")
	dl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	chip_d.add_child(dl)
	return v


func _close() -> void:
	if _closing:
		return
	_closing = true
	var tw := create_tween()
	tw.tween_property(self, "modulate:a", 0.0, 0.12)
	tw.tween_callback(func():
		closed.emit()
		queue_free()
	)


func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_ESCAPE or event.keycode == KEY_H or event.keycode == KEY_F1:
			_close()
		get_viewport().set_input_as_handled()
