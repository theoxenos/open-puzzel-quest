class_name StatBar
extends Control
## Smoothly animated HP bar with centered label.

var target_ratio := 1.0
var display_ratio := 1.0
var fill_color := Color("#b8483c")
var fill_color_low := Color("#d65a3e")
var bg_color := Color(0.04, 0.032, 0.044, 0.96)
var border_color := Color(0.65, 0.5, 0.28, 0.85)
var label_text := ""
var label_size := 15
var _speed := 5.5
var _flash := 0.0
var _flash_color := Color(1, 1, 1, 1)


func _init(p_ratio: float = 1.0, p_fill: Color = Color("#b8483c"), p_height: float = 24.0) -> void:
	target_ratio = p_ratio
	display_ratio = p_ratio
	fill_color = p_fill
	custom_minimum_size = Vector2(120, p_height)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func set_values(ratio_value: float, text: String, instant: bool = false) -> void:
	var was := target_ratio
	target_ratio = clampf(ratio_value, 0.0, 1.0)
	label_text = text
	if instant:
		display_ratio = target_ratio
	if target_ratio < was:
		_flash = 1.0
	queue_redraw()


func _process(delta: float) -> void:
	var changed := false
	if absf(display_ratio - target_ratio) > 0.0005:
		display_ratio = lerpf(display_ratio, target_ratio, clampf(delta * _speed, 0.0, 1.0))
		if absf(display_ratio - target_ratio) < 0.001:
			display_ratio = target_ratio
		changed = true
	if _flash > 0.0:
		_flash = maxf(0.0, _flash - delta * 3.0)
		changed = true
	if changed:
		queue_redraw()


func _draw() -> void:
	var rect := Rect2(Vector2.ZERO, size)
	var col := fill_color.lerp(fill_color_low, clampf(1.0 - display_ratio * 1.25, 0.0, 1.0))
	GrimUI.draw_bar(self, rect, display_ratio, col, bg_color, border_color, 4)
	if _flash > 0.0:
		var fr := rect.grow(-2.0)
		fr.size.x *= maxf(0.0, display_ratio)
		if fr.size.x > 1.0:
			draw_rect(fr, Color(1, 1, 1, 0.28 * _flash))
	if label_text != "":
		var f := GrimUI.font("label")
		var ts := f.get_string_size(label_text, HORIZONTAL_ALIGNMENT_LEFT, -1, label_size)
		var pos := Vector2((size.x - ts.x) * 0.5 + 1.0, (size.y + ts.y * 0.62) * 0.5 + 1.5)
		draw_string(f, pos, label_text, HORIZONTAL_ALIGNMENT_LEFT, -1, label_size, Color(0, 0, 0, 0.8))
		draw_string(f, pos - Vector2(1.0, 1.0), label_text, HORIZONTAL_ALIGNMENT_LEFT, -1, label_size, Color("#fff1d6"))
