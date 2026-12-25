class_name EmberField
extends Control
## Lightweight drifting ember / ash particle layer.

var count := 36
var colors: Array[Color] = [Color("#ffb347"), Color("#ff7a2f"), Color("#ffd985")]
var rising := true
var speed_scale := 1.0
var max_size := 3.2
var drift := 0.03
var _embers: Array = []
var _rng := RandomNumberGenerator.new()
var _time := 0.0


func _init(p_count: int = 36, p_rising: bool = true, p_max_size: float = 3.2, p_colors: Array[Color] = []) -> void:
	count = p_count
	rising = p_rising
	max_size = p_max_size
	if p_colors.size() > 0:
		colors = p_colors
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_rng.seed = 1337 + count
	for i in count:
		_embers.append(_new_ember(true))


func _new_ember(random_y: bool = false) -> Dictionary:
	var life := _rng.randf_range(4.0, 10.0)
	return {
		"pos": Vector2(_rng.randf(), _rng.randf() if random_y else (1.02 if rising else -0.02)),
		"vel": Vector2(_rng.randf_range(-drift, drift), (-_rng.randf_range(0.025, 0.085) if rising else _rng.randf_range(0.02, 0.06)) * speed_scale),
		"life": _rng.randf() * life if random_y else 0.0,
		"max_life": life,
		"size": _rng.randf_range(max_size * 0.45, max_size),
		"phase": _rng.randf() * TAU,
		"color": colors[_rng.randi_range(0, colors.size() - 1)],
	}


func _process(delta: float) -> void:
	if _embers.is_empty():
		return
	_time += delta
	for i in _embers.size():
		var e: Dictionary = _embers[i]
		e.life += delta
		var p: Vector2 = e.pos + e.vel * delta
		p.x += sin(_time * 0.7 + e.phase) * 0.018 * delta
		e.pos = p
		if e.life >= e.max_life or p.y < -0.04 or p.y > 1.04 or p.x < -0.04 or p.x > 1.04:
			_embers[i] = _new_ember(false)
	queue_redraw()


func _draw() -> void:
	if _embers.is_empty():
		return
	for e in _embers:
		var t: float = clampf(float(e.life) / float(e.max_life), 0.0, 1.0)
		var alpha: float = sin(t * PI)
		alpha = alpha * alpha
		var p: Vector2 = Vector2(e.pos.x * size.x, e.pos.y * size.y)
		var pulse: float = 0.7 + 0.3 * sin(_time * 2.2 + e.phase)
		var r: float = float(e.size) * pulse
		var col: Color = e.color
		draw_circle(p, r * 2.6, Color(col.r, col.g, col.b, alpha * 0.10))
		draw_circle(p, r * 1.4, Color(col.r, col.g, col.b, alpha * 0.25))
		draw_circle(p, r, Color(col.r, col.g, col.b, alpha * 0.95))
