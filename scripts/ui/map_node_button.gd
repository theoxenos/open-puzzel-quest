class_name MapNodeButton
extends Control
## Interactive medallion on the pilgrimage map.

signal node_pressed(node_id: String)
signal node_hovered(node_id: String, entered: bool)

const NODE_SIZE := Vector2(188, 168)
const CENTER := Vector2(94, 66)
const MED_RADIUS := 37.0
const CIRCLE_SHADER := """
shader_type canvas_item;
void fragment() {
	vec4 c = texture(TEXTURE, UV);
	vec2 d = UV - vec2(0.5);
	float a = smoothstep(0.5, 0.47, length(d));
	COLOR = vec4(c.rgb, c.a * a);
}
"""

var node_id := ""
var node_data: Dictionary = {}
var enemy: Dictionary = {}
var state := "locked"           # available | cleared | locked
var _thumb: TextureRect
var _hovered := false
var _pressed := false
var _time := 0.0
var _state_color := Color("#77707a")
var _accent := GrimUI.C_GOLD


func _init(p_node_id: String = "", p_node_data: Dictionary = {}, p_state: String = "locked") -> void:
	node_id = p_node_id
	node_data = p_node_data
	state = p_state


func _ready() -> void:
	custom_minimum_size = NODE_SIZE
	size = NODE_SIZE
	pivot_offset = CENTER
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = Control.FOCUS_ALL
	_accent = _compute_accent()
	if node_data.get("type", "battle") == "battle":
		enemy = GameData.ENEMIES[String(node_data.enemy)]
		_thumb = TextureRect.new()
		_thumb.texture = GrimUI.load_tex(String(enemy.portrait))
		_thumb.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		_thumb.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		_thumb.size = Vector2(68, 68)
		_thumb.position = CENTER - Vector2(34, 34)
		_thumb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var mat := ShaderMaterial.new()
		var sh := Shader.new()
		sh.code = CIRCLE_SHADER
		mat.shader = sh
		_thumb.material = mat
		add_child(_thumb)
	_apply_state_visuals()
	mouse_entered.connect(func():
		_hovered = true
		Audio.hover()
		_tween_scale(1.075)
		node_hovered.emit(node_id, true)
		queue_redraw()
	)
	mouse_exited.connect(func():
		_hovered = false
		_tween_scale(1.0)
		node_hovered.emit(node_id, false)
		queue_redraw()
	)
	focus_entered.connect(func():
		_hovered = true
		_tween_scale(1.06)
		node_hovered.emit(node_id, true)
		queue_redraw()
	)
	focus_exited.connect(func():
		_hovered = false
		_tween_scale(1.0)
		node_hovered.emit(node_id, false)
		queue_redraw()
	)


func _tween_scale(target: float) -> void:
	var tw := create_tween()
	tw.tween_property(self, "scale", Vector2(target, target), 0.13).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


func _compute_accent() -> Color:
	if node_data.get("type", "battle") == "camp":
		return Color("#e6b05c")
	var e: Dictionary = GameData.ENEMIES.get(String(node_data.get("enemy", "")), {})
	return e.get("accent", GrimUI.C_GOLD)


func set_state(new_state: String) -> void:
	state = new_state
	_apply_state_visuals()
	queue_redraw()


func _apply_state_visuals() -> void:
	match state:
		"available":
			_state_color = Color("#f3cc78")
			mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
			if _thumb:
				_thumb.modulate = Color(1.0, 0.98, 0.94, 1.0)
		"cleared":
			_state_color = Color("#90ab88")
			mouse_default_cursor_shape = Control.CURSOR_ARROW
			if _thumb:
				_thumb.modulate = Color(0.56, 0.6, 0.56, 1.0)
		_:
			_state_color = Color("#928a9f")
			mouse_default_cursor_shape = Control.CURSOR_ARROW
			if _thumb:
				_thumb.modulate = Color(0.46, 0.47, 0.52, 0.98)


func _process(delta: float) -> void:
	_time += delta
	if state == "available" or _hovered or _pressed or has_focus():
		queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		accept_event()
		_fire()
	elif event is InputEventKey and event.pressed and (event.keycode == KEY_ENTER or event.keycode == KEY_KP_ENTER or event.keycode == KEY_SPACE):
		accept_event()
		_fire()


func _fire() -> void:
	_pressed = true
	_pressed = false
	node_pressed.emit(node_id)


func _banner_points(cx: float, cy: float, half_w: float, half_h: float, notch: float = 9.0) -> PackedVector2Array:
	return PackedVector2Array([
		Vector2(cx - half_w + notch, cy - half_h), Vector2(cx + half_w - notch, cy - half_h),
		Vector2(cx + half_w, cy), Vector2(cx + half_w - notch, cy + half_h),
		Vector2(cx - half_w + notch, cy + half_h), Vector2(cx - half_w, cy),
	])


func _draw() -> void:
	var c := CENTER
	var r := MED_RADIUS
	var col := _state_color
	var pulse := 0.5 + 0.5 * sin(_time * 3.6)
	var is_available := state == "available"
	var is_cleared := state == "cleared"
	var is_locked := state == "locked"
	var live := _hovered or has_focus()

	# Outer aura
	if is_available:
		draw_circle(c, r + 19.0, Color(0.02, 0.015, 0.025, 0.30))
		draw_circle(c, r + 13.0 + pulse * 3.0, Color(col.r, col.g, col.b, 0.07 + 0.05 * (1.0 - pulse)))
		draw_arc(c, r + 7.0 + pulse * 3.0, 0.0, TAU, 48, Color(col.r, col.g, col.b, 0.34 * (1.0 - pulse * 0.6)), 2.0, true)
	elif live:
		draw_circle(c, r + 14.0, Color(0.02, 0.015, 0.025, 0.42))
		draw_circle(c, r + 10.0, Color(col.r, col.g, col.b, 0.10))
	else:
		draw_circle(c, r + 11.0, Color(0.02, 0.015, 0.025, 0.34))
	if live:
		draw_arc(c, r + 6.5, 0.0, TAU, 48, Color(col.r, col.g, col.b, 0.5), 1.5, true)

	# Medallion body
	draw_circle(c + Vector2(0.0, 5.0), r + 5.0, Color(0.0, 0.0, 0.0, 0.45))
	draw_circle(c, r + 5.0, Color(0.035, 0.028, 0.04, 0.98))
	# Decorative pointed ring (8 diamonds)
	for i in 8:
		var a := float(i) * TAU / 8.0 + PI / 8.0
		var dp := c + Vector2(cos(a), sin(a)) * (r + 1.5)
		GrimUI.draw_diamond(self, dp, 3.2, Color(col.r, col.g, col.b, 0.85 if not is_locked else 0.45))
	if node_data.get("type", "battle") == "battle":
		# Portrait backing (thumbnail is a child on top)
		draw_circle(c, r - 1.0, Color(0.02, 0.015, 0.025, 1.0))
		if _thumb == null or _thumb.texture == null:
			GrimSigils.draw_icon(self, c, r * 0.52, "enemycrest", Color(col.r, col.g, col.b, 0.8 if not is_locked else 0.4), Color(0.035, 0.028, 0.04, 1.0))
		if is_locked or is_cleared:
			draw_circle(c, r - 2.0, Color(0.03, 0.025, 0.04, 0.25 if is_cleared else 0.48))
	else:
		# Camp medallion
		draw_circle(c, r - 1.0, Color(0.075, 0.06, 0.07, 1.0))
		draw_circle(c + Vector2(0.0, -3.0), r - 9.0, Color(0.12, 0.09, 0.085, 1.0))
		var icon_col := Color("#f0c778") if not is_locked else Color(0.46, 0.42, 0.4)
		GrimSigils.draw_icon(self, c + Vector2(0.0, 1.0), r * 0.62, "camp", icon_col, Color(0.075, 0.06, 0.07, 1.0))
	# Ring strokes
	draw_arc(c, r + 2.0, 0.0, TAU, 56, col, 2.8 if not is_locked else 2.0, true)
	draw_arc(c, r - 3.0, 0.0, TAU, 48, Color(col.r, col.g, col.b, 0.32), 1.2, true)
	if live:
		draw_arc(c, r + 5.0, -2.5, -0.4, 20, Color(1.0, 1.0, 0.92, 0.8), 2.0, true)

	# Cleared / locked seal
	if is_cleared:
		var sc := c + Vector2(r * 0.78, r * 0.72)
		draw_circle(sc, 13.0, Color(0.045, 0.04, 0.05, 0.98))
		draw_circle(sc, 10.5, Color("#93ad86"))
		draw_arc(sc, 13.0, 0.0, TAU, 24, Color("#d7e6c8"), 1.2, true)
		GrimSigils.draw_icon(self, sc, 6.0, "check", Color("#152014"), Color("#152014"))
	elif is_locked:
		var lc := c + Vector2(0.0, 2.0)
		draw_circle(lc, 15.5, Color(0.03, 0.026, 0.036, 0.9))
		draw_arc(lc, 15.5, 0.0, TAU, 28, Color(0.52, 0.47, 0.55, 0.85), 1.2, true)
		GrimSigils.draw_icon(self, lc, 8.5, "lock", Color("#9a92a2"), Color(0.03, 0.026, 0.036, 1.0))

	# Elite / boss tag
	if node_data.get("type", "battle") == "battle" and enemy.size() > 0:
		var kind := String(enemy.kind)
		if kind == "elite" or kind == "boss":
			var tag := "ELITE" if kind == "elite" else "BOSS"
			var tag_col := Color("#f4c76f") if kind == "boss" else Color("#e48562")
			if is_locked:
				tag_col = Color(0.55, 0.5, 0.47)
			var tf := GrimUI.font("eyebrow")
			var tw := tf.get_string_size(tag, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x
			var ty := 15.0
			draw_string(tf, Vector2(c.x - 70.0, ty), tag, HORIZONTAL_ALIGNMENT_CENTER, 140.0, 11, tag_col)
			GrimUI.draw_diamond(self, Vector2(c.x - tw * 0.5 - 12.0, ty - 4.0), 2.8, tag_col)
			GrimUI.draw_diamond(self, Vector2(c.x + tw * 0.5 + 12.0, ty - 4.0), 2.8, tag_col)

	# Name banner
	var label := String(node_data.get("label", node_id)).to_upper()
	var lf := GrimUI.font("label")
	var fs := 14
	var text_w := lf.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	if text_w > 160.0:
		fs = 13
		text_w = lf.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	if text_w > 168.0:
		fs = 12
		text_w = lf.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var half_w := clampf(text_w * 0.5 + 22.0, 56.0, 93.0)
	var cy := 128.0
	var pts := _banner_points(c.x, cy, half_w, 14.0, 8.0)
	var bg_col := Color(0.05, 0.04, 0.055, 0.96)
	if is_available:
		bg_col = Color(0.11, 0.082, 0.06, 0.97)
	elif is_cleared:
		bg_col = Color(0.065, 0.08, 0.06, 0.93)
	elif is_locked:
		bg_col = Color(0.05, 0.045, 0.058, 0.86)
	draw_colored_polygon(pts, bg_col)
	var closed := PackedVector2Array()
	for p in pts:
		closed.append(p)
	closed.append(pts[0])
	draw_polyline(closed, Color(col.r, col.g, col.b, 0.9 if not is_locked else 0.7), 1.4, true)
	var text_col := Color("#fff2d8") if live and not is_locked else col.lerp(GrimUI.C_PARCHMENT, 0.62 if not is_locked else 0.5)
	if is_locked and live:
		text_col = col.lerp(GrimUI.C_PARCHMENT, 0.8)
	draw_string(lf, Vector2(c.x - 86.0, cy + 5.0), label, HORIZONTAL_ALIGNMENT_CENTER, 172.0, fs, text_col)
