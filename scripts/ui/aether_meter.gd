class_name AetherMeter
extends Control
## Compact Aether readout with ten crystal pips.

var value := 0
var max_value := 10
var pip_color := Color("#86d0ee")


func _init(p_value: int = 0, p_max: int = 10) -> void:
	value = p_value
	max_value = p_max
	custom_minimum_size = Vector2(170, 36)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func set_value(v: int) -> void:
	value = clampi(v, 0, max_value)
	queue_redraw()


func _draw() -> void:
	var w := size.x
	var h := size.y
	draw_style_box(GrimUI.make_style(Color(0.04, 0.06, 0.085, 0.92), Color(0.36, 0.62, 0.78, 0.5), 1, 4), Rect2(Vector2.ZERO, size))
	# Crystal
	GrimSigils.draw_icon(self, Vector2(19.0, h * 0.5), 10.5, "aether", pip_color.lerp(Color.WHITE, 0.15), Color(0.04, 0.06, 0.085, 1.0))
	draw_string(GrimUI.font("eyebrow"), Vector2(35.0, 14.5), "AETHER", HORIZONTAL_ALIGNMENT_LEFT, -1, 9.5, Color(0.56, 0.8, 0.92, 0.9))
	draw_string(GrimUI.font("heading"), Vector2(35.0, 29.5), "%d / %d" % [value, max_value], HORIZONTAL_ALIGNMENT_LEFT, -1, 15.5, Color("#f2e8d4"))
	# Pips
	var start_x := 104.0
	var avail := w - start_x - 10.0
	if avail < 30.0:
		return
	var step := avail / float(max_value)
	var cy := h * 0.5
	for i in max_value:
		var cx := start_x + step * (float(i) + 0.5)
		var filled := i < value
		if filled:
			draw_circle(Vector2(cx, cy), 6.4, Color(0.35, 0.72, 0.92, 0.16))
			GrimUI.draw_diamond(self, Vector2(cx, cy), 4.5, pip_color.lerp(Color.WHITE, 0.15))
		else:
			GrimUI.draw_diamond(self, Vector2(cx, cy), 4.2, Color(0.11, 0.16, 0.21, 0.95))
			var pts := PackedVector2Array([
				Vector2(cx, cy - 4.2), Vector2(cx + 4.2, cy), Vector2(cx, cy + 4.2), Vector2(cx - 4.2, cy), Vector2(cx, cy - 4.2),
			])
			draw_polyline(pts, Color(0.34, 0.52, 0.64, 0.55), 1.0, true)
