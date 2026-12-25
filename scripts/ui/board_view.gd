class_name BoardView
extends Control
## Painted, animated Connect-Four board. Draws every token, slot, hint and shard in code.

signal column_clicked(col: int)

class TokenData:
	extends RefCounted
	var owner: int = 0
	var offset_y: float = 0.0
	var scale_f: float = 1.0
	var alpha: float = 1.0
	var glow: float = 0.0


var logic: BoardLogic
var tokens: Dictionary = {}      # Vector2i(col, row) -> TokenData
var _cell := 84.0
var _pad := 16.0
var _origin := Vector2.ZERO
var _board_size := Vector2.ZERO
var _frame_rect := Rect2()
var _frame_style: StyleBoxFlat
var _recess_style: StyleBoxFlat
var _hover_col := 3
var _interactive := false
var _hint_cols: Array[int] = []
var _danger_cols: Array[int] = []
var _hero_emblem := "knight"
var _enemy_accent := Color("#77d26d")
var _flash_runs: Array = []
var _glow_active := false
var _glow_level := 0.0
var _bursts: Array = []
var _rings: Array = []
var _time := 0.0
var _shake_time := 0.0
var _shake_dur := 0.0
var _shake_amp := 8.0
var _shake_base := 8.0
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	custom_minimum_size = Vector2(600, 520)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	focus_mode = Control.FOCUS_NONE
	_rng.seed = 90210
	resized.connect(_rebuild_geometry)
	_rebuild_geometry()


func configure(emblem: String, enemy_accent: Color) -> void:
	_hero_emblem = emblem
	_enemy_accent = enemy_accent
	queue_redraw()


func bind_logic(l: BoardLogic) -> void:
	logic = l
	sync_instant()


func _rebuild_geometry() -> void:
	if size.x <= 10.0 or size.y <= 10.0:
		return
	var avail_w := size.x - 12.0
	var avail_h := size.y - 8.0
	_cell = minf(avail_w / 7.4, avail_h / 6.4)
	_pad = _cell * 0.20
	_board_size = Vector2(_cell * 7.0, _cell * 6.0)
	_origin = Vector2((size.x - _board_size.x) * 0.5, (size.y - _board_size.y) * 0.5)
	_frame_rect = Rect2(_origin - Vector2(_pad, _pad), _board_size + Vector2(_pad * 2.0, _pad * 2.0))
	_frame_style = GrimUI.make_style(Color(0.075, 0.058, 0.069, 0.985), Color(0.52, 0.39, 0.22, 0.98), 2, 14, 0, 0, true)
	_frame_style.shadow_size = 22
	_frame_style.shadow_offset = Vector2(0, 9)
	_frame_style.shadow_color = Color(0, 0, 0, 0.6)
	_recess_style = GrimUI.make_style(Color(0.033, 0.028, 0.041, 1.0), Color(0.33, 0.25, 0.16, 0.95), 2, 8)
	queue_redraw()


func _new_token(owner: int) -> TokenData:
	var td := TokenData.new()
	td.owner = owner
	return td


func sync_instant(l: BoardLogic = null) -> void:
	if l != null:
		logic = l
	tokens.clear()
	_flash_runs.clear()
	_glow_active = false
	if logic != null:
		for r in BoardLogic.ROWS:
			for c in BoardLogic.COLS:
				var owner: int = logic.grid[r][c]
				if owner != BoardLogic.EMPTY:
					tokens[Vector2i(c, r)] = _new_token(owner)
	queue_redraw()


func set_interactive(value: bool) -> void:
	_interactive = value
	if value and _hover_col < 0:
		_hover_col = 3
	queue_redraw()


func set_hover_column(col: int) -> void:
	if col < 0 or col >= BoardLogic.COLS:
		return
	if _hover_col != col:
		_hover_col = col
		queue_redraw()


func get_hover_column() -> int:
	return _hover_col


func set_hints(hint_cols: Array[int], danger_cols: Array[int]) -> void:
	_hint_cols = hint_cols.duplicate()
	_danger_cols = danger_cols.duplicate()
	queue_redraw()


func set_enemy_accent(c: Color) -> void:
	_enemy_accent = c


func shake(amount: float = 8.0, duration: float = 0.3) -> void:
	_shake_base = amount
	_shake_amp = amount
	_shake_time = duration
	_shake_dur = duration


func _cell_center(col: int, row: int, offset_y: float = 0.0) -> Vector2:
	return _origin + Vector2((float(col) + 0.5) * _cell, (float(row) + 0.5) * _cell + offset_y)


func _col_at(pos: Vector2) -> int:
	var local := pos - _origin
	if local.x < 0.0 or local.y < 0.0 or local.x >= _board_size.x or local.y >= _board_size.y:
		return -1
	return clampi(int(local.x / _cell), 0, BoardLogic.COLS - 1)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		if _interactive:
			var col := _col_at(event.position)
			if col >= 0 and col != _hover_col:
				_hover_col = col
				Audio.hover()
		elif _hover_col != -1:
			_hover_col = -1
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		if _interactive:
			var col := _col_at(event.position)
			if col >= 0:
				accept_event()
				column_clicked.emit(col)


## Animates a token falling into its logical cell. The caller has already placed
## the token in BoardLogic.
func animate_drop(col: int, row: int, owner: int) -> void:
	var td := _new_token(owner)
	td.offset_y = -(float(row) + 1.9) * _cell
	tokens[Vector2i(col, row)] = td
	var fall_time := 0.17 + 0.035 * float(row + 1)
	var tw := create_tween()
	tw.tween_property(td, "offset_y", 0.0, fall_time).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	await tw.finished
	if not is_instance_valid(td):
		return
	_spawn_ring(_cell_center(col, row), owner, _cell * 0.36)
	td.scale_f = 1.09
	var tw2 := create_tween()
	tw2.tween_property(td, "scale_f", 1.0, 0.12).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	queue_redraw()


## Highlights all runs about to resolve.
func flash_lines(runs: Array, duration: float = 0.34) -> void:
	_flash_runs = runs.duplicate(true)
	_glow_active = true
	_glow_level = 0.0
	for run in runs:
		for cell in run.cells:
			if tokens.has(cell):
				tokens[cell].glow = 1.0
	var tw := create_tween()
	tw.tween_property(self, "_glow_level", 1.0, duration * 0.45).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(self, "_glow_level", 0.8, duration * 0.55)
	await tw.finished
	if not is_inside_tree():
		return


func clear_cells(cells: Array) -> void:
	_flash_runs.clear()
	_glow_active = false
	var tw := create_tween().set_parallel(true)
	var any := false
	for cell in cells:
		if not tokens.has(cell):
			continue
		var td: TokenData = tokens[cell]
		td.glow = 0.0
		_spawn_burst(_cell_center(cell.x, cell.y), _token_color(td.owner), 9)
		tw.tween_property(td, "scale_f", 0.0, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
		tw.tween_property(td, "alpha", 0.0, 0.2)
		any = true
	Audio.sfx("hit", -10.0)
	if not any:
		return
	await tw.finished
	if not is_inside_tree():
		return
	for cell in cells:
		tokens.erase(cell)
	queue_redraw()


## Must be called AFTER BoardLogic.remove_cells() and BoardLogic.apply_gravity().
## Re-maps visual tokens to their new rows and animates them dropping.
func animate_gravity() -> void:
	if logic == null:
		return
	var max_dur := 0.0
	for c in BoardLogic.COLS:
		var old_rows: Array[int] = []
		for r in BoardLogic.ROWS:
			if tokens.has(Vector2i(c, r)):
				old_rows.append(r)
		var new_rows: Array[int] = []
		for r in BoardLogic.ROWS:
			if logic.grid[r][c] != BoardLogic.EMPTY:
				new_rows.append(r)
		if old_rows.size() != new_rows.size():
			sync_instant()
			return
		var moved: Array = []
		for i in old_rows.size():
			var td: TokenData = tokens[Vector2i(c, old_rows[i])]
			var new_r: int = new_rows[i]
			var dist: int = new_r - old_rows[i]
			moved.append([new_r, td])
			if dist > 0:
				td.offset_y = -float(dist) * _cell
				var dur := 0.10 + 0.055 * float(dist)
				var tw := create_tween()
				tw.tween_property(td, "offset_y", 0.0, dur).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
				max_dur = maxf(max_dur, dur)
		for r in BoardLogic.ROWS:
			tokens.erase(Vector2i(c, r))
		for entry in moved:
			tokens[Vector2i(c, entry[0])] = entry[1]
	if max_dur > 0.0:
		await get_tree().create_timer(max_dur + 0.015).timeout
		for key in tokens:
			tokens[key].offset_y = 0.0
	queue_redraw()


func _token_color(owner: int) -> Color:
	if owner == BoardLogic.PLAYER:
		return GrimUI.C_GOLD
	return _enemy_accent.lerp(Color("#a7d687"), 0.45)


func _spawn_burst(center: Vector2, color: Color, amount: int) -> void:
	for i in amount:
		var ang := _rng.randf_range(0.0, TAU)
		var speed := _rng.randf_range(_cell * 1.4, _cell * 4.2)
		_bursts.append({
			"pos": center + Vector2(cos(ang), sin(ang)) * _cell * _rng.randf_range(0.05, 0.28),
			"vel": Vector2(cos(ang), sin(ang) - 0.55) * speed,
			"life": _rng.randf_range(0.38, 0.72),
			"max": 0.72,
			"size": _rng.randf_range(_cell * 0.045, _cell * 0.105),
			"rot": _rng.randf_range(0.0, TAU),
			"vrot": _rng.randf_range(-7.0, 7.0),
			"color": color.lerp(Color.WHITE, _rng.randf_range(0.0, 0.35)),
			"diamond": _rng.randf() > 0.45,
		})


func _spawn_ring(center: Vector2, owner: int, radius: float) -> void:
	_rings.append({"pos": center, "owner": owner, "r": radius, "life": 0.34, "max": 0.34})


func _process(delta: float) -> void:
	_time += delta
	# Particles
	var i := _bursts.size() - 1
	while i >= 0:
		var b: Dictionary = _bursts[i]
		b["life"] = float(b["life"]) - delta
		if float(b["life"]) <= 0.0:
			_bursts.remove_at(i)
		else:
			var vel: Vector2 = b["vel"]
			vel.y += _cell * 5.2 * delta
			var pos: Vector2 = b["pos"]
			pos += vel * delta
			b["vel"] = vel
			b["pos"] = pos
			b["rot"] = float(b["rot"]) + float(b["vrot"]) * delta
		i -= 1
	i = _rings.size() - 1
	while i >= 0:
		var ring: Dictionary = _rings[i]
		ring["life"] = float(ring["life"]) - delta
		if float(ring["life"]) <= 0.0:
			_rings.remove_at(i)
		i -= 1
	# Screen shake
	if _shake_time > 0.0:
		_shake_time = maxf(0.0, _shake_time - delta)
		_shake_amp = _shake_base * (_shake_time / maxf(0.001, _shake_dur))
	queue_redraw()


func _draw() -> void:
	if _cell <= 1.0:
		_rebuild_geometry()
	var shake_off := Vector2.ZERO
	if _shake_time > 0.0:
		shake_off = Vector2(_rng.randf_range(-1.0, 1.0), _rng.randf_range(-1.0, 1.0)) * _shake_amp
	draw_set_transform(shake_off, 0.0, Vector2.ONE)
	_draw_frame()
	_draw_column_tints()
	_draw_runs()
	_draw_tokens()
	_draw_ghost()
	_draw_markers()
	_draw_particles()
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw_frame() -> void:
	draw_style_box(_frame_style, _frame_rect)
	# Recessed well
	var recess := Rect2(_origin - Vector2(_pad * 0.46, _pad * 0.46), _board_size + Vector2(_pad * 0.92, _pad * 0.92))
	draw_style_box(_recess_style, recess)
	# Wood/iron inlay lines
	for c in range(1, BoardLogic.COLS):
		var x := _origin.x + float(c) * _cell
		draw_line(Vector2(x, _origin.y - _pad * 0.30), Vector2(x, _origin.y + _board_size.y + _pad * 0.30), Color(0.0, 0.0, 0.0, 0.28), 1.5)
	# Holes
	for r in BoardLogic.ROWS:
		for c in BoardLogic.COLS:
			var ctr := _cell_center(c, r)
			draw_circle(ctr, _cell * 0.425, Color(0.018, 0.014, 0.024, 1.0))
			draw_circle(ctr + Vector2(0, _cell * 0.018), _cell * 0.39, Color(0.048, 0.038, 0.056, 1.0))
			draw_arc(ctr, _cell * 0.405, 0.12 * PI, 0.88 * PI, 20, Color(1.0, 0.86, 0.66, 0.075), maxf(1.0, _cell * 0.018), true)
			draw_arc(ctr, _cell * 0.405, 1.12 * PI, 1.88 * PI, 20, Color(0.0, 0.0, 0.0, 0.5), maxf(1.5, _cell * 0.035), true)
	# Outer gold line and corner bits
	GrimUI.draw_corner_brackets(self, _frame_rect.grow(-4.0), GrimUI.with_alpha(GrimUI.C_GOLD, 0.85), _pad * 0.7, 2.0)
	for corner in [
		_frame_rect.position + Vector2(_pad * 0.42, _pad * 0.42),
		Vector2(_frame_rect.end.x - _pad * 0.42, _frame_rect.position.y + _pad * 0.42),
		_frame_rect.position + Vector2(_pad * 0.42, _frame_rect.size.y - _pad * 0.42),
		_frame_rect.end - Vector2(_pad * 0.42, _pad * 0.42),
	]:
		draw_circle(corner, maxf(2.0, _pad * 0.12), Color(0.72, 0.55, 0.3, 0.9))
	# Subtle top ornaments at column centers
	for c in BoardLogic.COLS:
		var x := _origin.x + (float(c) + 0.5) * _cell
		GrimUI.draw_diamond(self, Vector2(x, _frame_rect.position.y + _pad * 0.5), maxf(2.0, _pad * 0.10), Color(0.72, 0.55, 0.3, 0.55))


func _draw_column_tints() -> void:
	if logic == null:
		return
	# Hints / danger
	for c in _danger_cols:
		var rect := Rect2(_origin.x + float(c) * _cell + 2.0, _origin.y, _cell - 4.0, _board_size.y)
		draw_rect(rect, Color(0.9, 0.22, 0.16, 0.10))
	for c in _hint_cols:
		var rect := Rect2(_origin.x + float(c) * _cell + 2.0, _origin.y, _cell - 4.0, _board_size.y)
		draw_rect(rect, Color(1.0, 0.78, 0.34, 0.11))
	# Hover column
	if _interactive and _hover_col >= 0 and logic.can_drop(_hover_col):
		var x0 := _origin.x + float(_hover_col) * _cell
		var col_rect := Rect2(x0 + 2.0, _origin.y, _cell - 4.0, _board_size.y)
		GrimUI.draw_vertical_gradient(self, col_rect, Color(1.0, 0.8, 0.42, 0.02), Color(1.0, 0.8, 0.42, 0.10), 12)
		draw_line(Vector2(x0 + 1.0, _origin.y + 4.0), Vector2(x0 + 1.0, _origin.y + _board_size.y - 4.0), Color(1.0, 0.86, 0.56, 0.28), 1.0)
		draw_line(Vector2(x0 + _cell - 1.0, _origin.y + 4.0), Vector2(x0 + _cell - 1.0, _origin.y + _board_size.y - 4.0), Color(1.0, 0.86, 0.56, 0.28), 1.0)


func _draw_runs() -> void:
	if _flash_runs.is_empty():
		return
	var level := maxf(0.15, _glow_level)
	for run in _flash_runs:
		var cells: Array = run.cells
		if cells.is_empty():
			continue
		var owner: int = run.owner
		var base_col := GrimUI.C_GOLD if owner == BoardLogic.PLAYER else _enemy_accent.lerp(Color("#d8ffb0"), 0.35)
		var p1 := _cell_center(cells[0].x, cells[0].y)
		var p2 := _cell_center(cells[cells.size() - 1].x, cells[cells.size() - 1].y)
		draw_line(p1, p2, Color(base_col.r, base_col.g, base_col.b, 0.17 * level), _cell * 0.72, true)
		draw_line(p1, p2, Color(base_col.r, base_col.g, base_col.b, 0.36 * level), _cell * 0.16, true)
		draw_line(p1, p2, Color(1, 1, 1, 0.32 * level), maxf(1.5, _cell * 0.03), true)


func _draw_tokens() -> void:
	# Draw lower tokens first so falling tokens pass in front of holes naturally.
	for key in tokens:
		var td: TokenData = tokens[key]
		if td.scale_f <= 0.01 or td.alpha <= 0.01:
			continue
		var center := _cell_center(key.x, key.y, td.offset_y)
		var radius := _cell * 0.405 * td.scale_f
		var glow := td.glow * maxf(0.2, _glow_level)
		_draw_token_shape(center, td.owner, radius, td.alpha, glow, td.scale_f)


func _draw_token_shape(center: Vector2, owner: int, radius: float, alpha: float, glow: float, scale_f: float = 1.0) -> void:
	var r := radius
	if owner == BoardLogic.PLAYER:
		# Soft drop shadow
		draw_circle(center + Vector2(0.0, r * 0.11), r * 1.04, Color(0, 0, 0, 0.42 * alpha))
		# Rim and golden face
		draw_circle(center, r, Color(0.27, 0.13, 0.09, alpha))
		draw_circle(center, r * 0.94, Color(0.66, 0.38, 0.16, alpha))
		draw_circle(center, r * 0.88, Color(0.82, 0.55, 0.22, alpha))
		draw_circle(center + Vector2(0.0, -r * 0.06), r * 0.78, Color(0.90, 0.66, 0.29, alpha))
		draw_circle(center + Vector2(0.0, -r * 0.12), r * 0.61, Color(0.94, 0.73, 0.36, alpha))
		# Bevel highlights
		draw_arc(center, r * 0.94, -2.8, -0.55, 26, Color(1.0, 0.92, 0.72, 0.6 * alpha), maxf(1.5, r * 0.06), true)
		draw_arc(center, r * 0.92, 0.4, 2.3, 26, Color(0.24, 0.10, 0.07, 0.48 * alpha), maxf(1.5, r * 0.075), true)
		draw_arc(center + Vector2(0.0, -r * 0.03), r * 0.80, 0.0, TAU, 36, Color(0.42, 0.2, 0.08, 0.28 * alpha), maxf(1.0, r * 0.035), true)
		# Emblem
		GrimSigils.draw_icon(self, center + Vector2(0.0, r * 0.02), r * 0.53, _hero_emblem,
			Color(0.24, 0.105, 0.05, alpha), Color(0.92, 0.68, 0.32, alpha))
		# Specular glint
		draw_circle(center + Vector2(-r * 0.36, -r * 0.42), r * 0.11, Color(1.0, 1.0, 0.9, 0.28 * alpha))
		if glow > 0.01:
			var gc := GrimUI.C_GOLD_BRIGHT
			draw_arc(center, r * 1.10, 0.0, TAU, 40, Color(gc.r, gc.g, gc.b, 0.78 * alpha * glow), maxf(2.0, r * 0.12), true)
			draw_arc(center, r * 1.26, 0.0, TAU, 40, Color(gc.r, gc.g, gc.b, 0.26 * alpha * glow), maxf(1.5, r * 0.06), true)
	else:
		# Hollow side: blackened octagonal ironstone with a sickly crest.
		var rot := PI / 8.0
		draw_colored_polygon(_regular_poly(center + Vector2(0.0, r * 0.12), r * 1.07, 8, rot), Color(0, 0, 0, 0.45 * alpha))
		draw_colored_polygon(_regular_poly(center, r, 8, rot), Color(0.19, 0.21, 0.19, alpha))
		draw_colored_polygon(_regular_poly(center, r * 0.86, 8, rot), Color(0.068, 0.072, 0.084, alpha))
		var inner_pts := _regular_poly(center, r * 0.74, 8, rot)
		var icon_col := _enemy_accent.lerp(Color("#d3e3c0"), 0.5)
		draw_polyline(_closed_poly(inner_pts), Color(icon_col.r, icon_col.g, icon_col.b, 0.42 * alpha), maxf(1.5, r * 0.055), true)
		# Bevel lights on upper edges
		for i in 4:
			var a0 := float(i) * PI * 0.25 + rot
			var a1 := float(i + 1) * PI * 0.25 + rot
			var p0 := center + Vector2(cos(a0), sin(a0)) * r * 0.9
			var p1 := center + Vector2(cos(a1), sin(a1)) * r * 0.9
			draw_line(p0, p1, Color(0.62, 0.68, 0.6, 0.36 * alpha), maxf(1.5, r * 0.06), true)
		# Rivets
		for i in 8:
			var a := (float(i) + 0.5) * PI * 0.25 + rot
			var pt := center + Vector2(cos(a), sin(a)) * r * 0.91
			draw_circle(pt, r * 0.055, Color(0.42, 0.45, 0.4, alpha * 0.9))
		# Crest
		GrimSigils.draw_icon(self, center + Vector2(0.0, r * 0.01), r * 0.56, "enemycrest",
			Color(icon_col.r, icon_col.g, icon_col.b, alpha), Color(0.07, 0.075, 0.085, alpha))
		if glow > 0.01:
			var gc2 := _enemy_accent.lerp(Color("#e4ffcc"), 0.35)
			draw_arc(center, r * 1.11, 0.0, TAU, 40, Color(gc2.r, gc2.g, gc2.b, 0.8 * alpha * glow), maxf(2.0, r * 0.12), true)
			draw_arc(center, r * 1.27, 0.0, TAU, 40, Color(gc2.r, gc2.g, gc2.b, 0.25 * alpha * glow), maxf(1.5, r * 0.06), true)


func _regular_poly(center: Vector2, radius: float, sides: int, rotation: float = 0.0) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in sides:
		var a := rotation + TAU * float(i) / float(sides)
		pts.append(center + Vector2(cos(a), sin(a)) * radius)
	return pts


func _closed_poly(pts: PackedVector2Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p in pts:
		out.append(p)
	if pts.size() > 0:
		out.append(pts[0])
	return out


func _draw_ghost() -> void:
	if not _interactive or logic == null or _hover_col < 0 or not _flash_runs.is_empty():
		return
	if not logic.can_drop(_hover_col):
		return
	var landing := logic.landing_row(_hover_col)
	if landing < 0:
		return
	var bob := sin(_time * 4.2) * _cell * 0.028
	var center := _cell_center(_hover_col, landing, bob)
	var r := _cell * 0.39
	# Pulsing placement ring
	var pulse := 0.5 + 0.5 * sin(_time * 4.2)
	draw_arc(center, r * (1.16 + pulse * 0.06), 0.0, TAU, 36, Color(1.0, 0.85, 0.55, 0.28 + pulse * 0.18), maxf(1.5, _cell * 0.025), true)
	_draw_token_shape(center, BoardLogic.PLAYER, r, 0.42, 0.0)


func _draw_markers() -> void:
	var top_y := _frame_rect.position.y + _pad * 0.5
	for c in _danger_cols:
		var ctr := Vector2(_origin.x + (float(c) + 0.5) * _cell, top_y)
		var pulse := 0.65 + 0.35 * sin(_time * 6.0)
		draw_circle(ctr, _pad * 0.42, Color(0.25, 0.06, 0.05, 0.9))
		GrimUI.draw_diamond(self, ctr, _pad * 0.24, Color(1.0, 0.38, 0.28, pulse))
	for c in _hint_cols:
		var ctr := Vector2(_origin.x + (float(c) + 0.5) * _cell, top_y)
		var pulse := 0.65 + 0.35 * sin(_time * 5.0)
		draw_circle(ctr, _pad * 0.42, Color(0.26, 0.18, 0.06, 0.95))
		GrimUI.draw_diamond(self, ctr, _pad * 0.25, Color(1.0, 0.84, 0.45, pulse))
	if _interactive and _hover_col >= 0 and logic != null and logic.can_drop(_hover_col):
		var cx := _origin.x + (float(_hover_col) + 0.5) * _cell
		var tip_y := _origin.y - _cell * 0.035
		draw_colored_polygon(PackedVector2Array([
			Vector2(cx, tip_y), Vector2(cx - _cell * 0.10, tip_y - _cell * 0.11), Vector2(cx + _cell * 0.10, tip_y - _cell * 0.11),
		]), Color(1.0, 0.85, 0.55, 0.82))


func _draw_particles() -> void:
	for ring in _rings:
		var t: float = 1.0 - float(ring.life) / float(ring.max)
		var col := GrimUI.C_GOLD if ring.owner == BoardLogic.PLAYER else _enemy_accent
		draw_arc(ring.pos, float(ring.r) + t * _cell * 0.25, 0.0, TAU, 32, Color(col.r, col.g, col.b, (1.0 - t) * 0.55), maxf(1.5, _cell * 0.03 * (1.0 - t * 0.5)), true)
	for b in _bursts:
		var alpha: float = clampf(float(b.life) / 0.35, 0.0, 1.0)
		var col: Color = b.color
		var s: float = b.size
		if b.diamond:
			var pts := PackedVector2Array()
			for i in 4:
				var a: float = float(b.rot) + TAU * float(i) / 4.0
				pts.append(b.pos + Vector2(cos(a), sin(a) * 1.5) * s)
			draw_colored_polygon(pts, Color(col.r, col.g, col.b, alpha))
		else:
			draw_circle(b.pos, s * 0.7, Color(col.r, col.g, col.b, alpha))
			draw_circle(b.pos, s * 1.6, Color(col.r, col.g, col.b, alpha * 0.18))
