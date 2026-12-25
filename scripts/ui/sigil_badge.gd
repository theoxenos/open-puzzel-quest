class_name SigilBadge
extends Control
## Small circular emblem with a hand-drawn sigil.

var kind := "flame"
var icon_color := GrimUI.C_GOLD
var disc_color := Color(0.08, 0.065, 0.085, 0.95)
var ring_color := Color(0.65, 0.5, 0.28, 0.8)
var glow := false
var inner_radius := 0.62


func _init(p_kind: String = "flame", p_color: Color = GrimUI.C_GOLD, p_size: float = 40.0, p_disc: Color = Color(0.08, 0.065, 0.085, 0.95), p_ring: Color = Color(0.65, 0.5, 0.28, 0.8)) -> void:
	kind = p_kind
	icon_color = p_color
	disc_color = p_disc
	ring_color = p_ring
	custom_minimum_size = Vector2(p_size, p_size)
	size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	size_flags_vertical = Control.SIZE_SHRINK_CENTER
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _ready() -> void:
	resized.connect(queue_redraw)


func _draw() -> void:
	var c := size * 0.5
	var r := minf(size.x, size.y) * 0.5
	draw_circle(c, r - 1.0, disc_color)
	draw_arc(c, r - 1.5, 0.0, TAU, 36, ring_color, maxf(1.5, r * 0.07), true)
	draw_arc(c, r * 0.86, 0.0, TAU, 32, GrimUI.with_alpha(ring_color, 0.25), 1.0, true)
	GrimSigils.draw_icon(self, c, r * inner_radius, kind, icon_color, Color(disc_color.r, disc_color.g, disc_color.b, 1.0), glow)
