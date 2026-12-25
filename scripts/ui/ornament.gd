class_name Ornament
extends Control
## Decorative horizontal divider with a central diamond.

var color := GrimUI.C_GOLD
var alpha := 0.75
var diamond_size := 4.5


func _init(p_color: Color = GrimUI.C_GOLD, p_alpha: float = 0.75, p_width: float = 240.0, p_diamond: float = 4.5) -> void:
	color = p_color
	alpha = p_alpha
	diamond_size = p_diamond
	custom_minimum_size = Vector2(p_width, 20.0)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	size_flags_horizontal = Control.SIZE_SHRINK_CENTER


func _ready() -> void:
	resized.connect(queue_redraw)


func _draw() -> void:
	var mid := Vector2(size.x * 0.5, size.y * 0.5)
	var c := GrimUI.with_alpha(color, alpha)
	var gap := diamond_size * 2.4
	draw_line(Vector2(0.0, mid.y), Vector2(mid.x - gap, mid.y), c, 1.0, true)
	draw_line(Vector2(mid.x + gap, mid.y), Vector2(size.x, mid.y), c, 1.0, true)
	GrimUI.draw_diamond(self, mid, diamond_size, c)
	GrimUI.draw_diamond(self, Vector2(mid.x - gap - 5.0, mid.y), diamond_size * 0.45, c)
	GrimUI.draw_diamond(self, Vector2(mid.x + gap + 5.0, mid.y), diamond_size * 0.45, c)
	var end_c := GrimUI.with_alpha(color, alpha * 0.5)
	GrimUI.draw_diamond(self, Vector2(0.0, mid.y), 2.2, end_c)
	GrimUI.draw_diamond(self, Vector2(size.x, mid.y), 2.2, end_c)
