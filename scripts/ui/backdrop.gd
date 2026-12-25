class_name Backdrop
extends Control
## Full-rect painted backdrop with cinematic scrims so UI stays legible.

var texture_path := ""
var texture: Texture2D
var dim := 0.22
var tint := Color(0.035, 0.028, 0.045)
var top_fade := 0.82
var bottom_fade := 0.86
var side_fade := 0.0
var zoom := 1.0
var focus := Vector2(0.5, 0.5)
var fallback_tint := Color(0.07, 0.055, 0.08)


func setup(path: String, p_dim: float = 0.22, p_top: float = 0.82, p_bottom: float = 0.86, p_side: float = 0.0, p_zoom: float = 1.0, p_focus: Vector2 = Vector2(0.5, 0.5)) -> Backdrop:
	texture_path = path
	dim = p_dim
	top_fade = p_top
	bottom_fade = p_bottom
	side_fade = p_side
	zoom = p_zoom
	focus = p_focus
	return self


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if texture_path != "":
		texture = GrimUI.load_tex(texture_path)
	resized.connect(queue_redraw)


func _draw() -> void:
	var full := Rect2(Vector2.ZERO, size)
	if texture != null:
		GrimUI.draw_cover(self, texture, full, zoom, focus)
	else:
		# Graceful fallback when art is missing.
		draw_rect(full, fallback_tint)
		GrimUI.draw_vertical_gradient(self, Rect2(0, 0, size.x, size.y * 0.6), Color(0.14, 0.1, 0.12), Color(0.05, 0.04, 0.06), 20)
	if dim > 0.0:
		draw_rect(full, Color(tint.r, tint.g, tint.b, dim))
	if top_fade > 0.0:
		GrimUI.draw_vertical_gradient(self, Rect2(0, 0, size.x, size.y * 0.42), Color(0.02, 0.016, 0.024, top_fade), Color(0.02, 0.016, 0.024, 0.0), 24)
	if bottom_fade > 0.0:
		GrimUI.draw_vertical_gradient(self, Rect2(0, size.y * 0.5, size.x, size.y * 0.5), Color(0.02, 0.016, 0.024, 0.0), Color(0.02, 0.016, 0.024, bottom_fade), 24)
	if side_fade > 0.0:
		GrimUI.draw_horizontal_gradient(self, Rect2(0, 0, size.x * 0.34, size.y), Color(0.02, 0.016, 0.024, side_fade), Color(0.02, 0.016, 0.024, 0.0), 20)
		GrimUI.draw_horizontal_gradient(self, Rect2(size.x * 0.66, 0, size.x * 0.34, size.y), Color(0.02, 0.016, 0.024, 0.0), Color(0.02, 0.016, 0.024, side_fade), 20)
