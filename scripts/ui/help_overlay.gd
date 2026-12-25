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


class GemChip:
	extends Control
	var color := Color.WHITE

	func _init(p_color: Color, p_size: float = 15.0) -> void:
		color = p_color
		custom_minimum_size = Vector2(p_size, p_size)
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		size_flags_vertical = Control.SIZE_SHRINK_CENTER

	func _draw() -> void:
		var c := size * 0.5
		var r := minf(size.x, size.y) * 0.5
		GrimUI.draw_diamond(self, c, r, Color(0.03, 0.025, 0.035, 0.95))
		GrimUI.draw_diamond(self, c, r * 0.82, color)
		GrimUI.draw_diamond(self, c + Vector2(-r * 0.18, -r * 0.2), r * 0.32, Color(1.0, 1.0, 1.0, 0.45))
		GrimUI.draw_diamond(self, c + Vector2(r * 0.16, r * 0.22), r * 0.26, Color(0.0, 0.0, 0.0, 0.18))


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

	# Two-pane layout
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

	left.add_child(_section("THE DUEL", "war", "You and your foe share an 8×8 board of six kinds of sigils — neither side owns them. Swap two orthogonally adjacent sigils to form a line of 3+ matching sigils: an Oathline. Illegal swaps bounce back and do not end your turn. Reduce the enemy's HP to zero to win.", GrimUI.C_GOLD))
	left.add_child(_section("OATHLINES & CASCADES", "shatter", "Matched sigils shatter, the rest fall, and new sigils fill from above. Cascades resolve automatically in waves (CHAIN ×N), and every wave's triggers belong to the side whose turn it is. 3 in a row = 1 Oathstrike trigger, 4 = 2, 5+ = 3; crossing horizontal and vertical matches each count separately.", Color("#e07a4a")))
	left.add_child(_section("AETHER & ABILITIES", "spark", "Gain 1 Aether at the start of your turn (Oathkeeper's Seal adds 1 more), and each of your Oathstrike triggers restores 1 more. Cast any number of affordable abilities before you swap — casting never ends your turn.", Color("#7fc9e8")))
	left.add_child(_section("BLOCK, WEAK & MORE", "shield", "Block absorbs damage and expires at the start of your next turn. Weak lowers outgoing damage by 25%. Vulnerable raises incoming damage by 50%. Blight deals its value at the start of your turn, ignores Block, then decreases by 1.", Color("#9fb4cf")))

	right.add_child(_section("YOUR TURN AT A GLANCE", "turn", "Gain Aether and trigger start-of-turn effects. Cast abilities, optionally drink one Healing Draught, then swap two adjacent sigils. A legal swap resolves with all its cascades, then the enemy takes its turn.", GrimUI.C_GOLD))
	right.add_child(_legend_block())
	right.add_child(_section("THE ENEMY & THE BOARD", "foe", "On the enemy's turn its Block expires, Blight ticks, and its special countdown advances (firing at zero). It then chooses a legal swap and collects any cascades. If no legal swaps remain, the sigils shift and the board is redealt.", Color("#c9a2e0")))
	right.add_child(_section("CONTROLS", "keys", "Mouse: click a sigil, then an adjacent sigil to swap (click it again to deselect). Keys: Arrows or WASD move the cursor · Space/Enter selects, then confirms the swap · 1/2/3 cast abilities · P drinks a Healing Draught · H or F1 opens this primer · M toggles sound · Esc closes overlays.", Color("#a9b6c4")))

	var footer := HBoxContainer.new()
	footer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(footer)
	var tip_icon := SigilBadge.new("flame", GrimUI.C_GOLD, 24.0)
	footer.add_child(tip_icon)
	var tip := GrimUI.label("Tip: Every legal swap can cascade into extra Oathlines — for you or the enemy. A fallen hero may always retry the battle; the pilgrimage remembers your camp.", 15, GrimUI.with_alpha(GrimUI.C_MUTED, 0.95), "italic")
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
		"foe": return "enemycrest"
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


func _trigger_example(count: int, suffix: String) -> HBoxContainer:
	var group := HBoxContainer.new()
	group.add_theme_constant_override("separation", 3)
	group.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for i in count:
		group.add_child(GemChip.new(GrimUI.C_GOLD_BRIGHT, 13.0))
	if suffix != "":
		var plus := GrimUI.label(suffix, 14, GrimUI.with_alpha(GrimUI.C_GOLD_BRIGHT, 0.9), "label")
		plus.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		group.add_child(plus)
	return group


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

	# Six kinds of sigil: no side owns them.
	var sigil_colors: Array[Color] = [
		Color("#e8583f"), Color("#f0b94d"), Color("#4fbf7a"),
		Color("#4f9fe0"), Color("#a274e0"), Color("#9fd9e6"),
	]
	var row1 := HBoxContainer.new()
	row1.add_theme_constant_override("separation", 4)
	row1.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(row1)
	for col in sigil_colors:
		row1.add_child(GemChip.new(col, 15.0))
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(4, 0)
	gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row1.add_child(gap)
	var kinds := GrimUI.label("Six kinds of sigil — neither side owns them", 15, GrimUI.C_PARCHMENT, "body_medium")
	kinds.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row1.add_child(kinds)

	# Trigger scaling: 3 = 1, 4 = 2, 5+ = 3.
	var row2 := HBoxContainer.new()
	row2.add_theme_constant_override("separation", 12)
	row2.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(row2)
	row2.add_child(_trigger_example(3, ""))
	var l1 := GrimUI.label("= 1 trigger", 14.5, GrimUI.C_TEXT, "body_medium")
	l1.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row2.add_child(l1)
	row2.add_child(_trigger_example(4, ""))
	var l2 := GrimUI.label("= 2 triggers", 14.5, GrimUI.C_TEXT, "body_medium")
	l2.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row2.add_child(l2)
	row2.add_child(_trigger_example(5, "+"))
	var l3 := GrimUI.label("= 3 triggers", 14.5, GrimUI.C_TEXT, "body_medium")
	l3.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row2.add_child(l3)

	# Suggested-swap hint marker.
	var row3 := HBoxContainer.new()
	row3.add_theme_constant_override("separation", 8)
	row3.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(row3)
	row3.add_child(DiamondChip.new(Color("#ffd985"), 5.0))
	var hl := GrimUI.label("Gold pulse: suggested swap on your turn", 15, GrimUI.C_TEXT, "body_medium")
	hl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row3.add_child(hl)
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
