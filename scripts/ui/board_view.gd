class_name BoardView
extends Control
## Painted, animated 8x8 match-3 battle board. Draws every frame, socket, gem,
## hint marker and gem shard procedurally in code (grimdark dark-gold style).

signal swap_requested(a: Vector2i, b: Vector2i)

const GEM_RUBY := Color("#e8583f")
const GEM_TOPAZ := Color("#f0b94d")
const GEM_EMERALD := Color("#4fbf7a")
const GEM_SAPPHIRE := Color("#4f9fe0")
const GEM_AMETHYST := Color("#a274e0")
const GEM_MOON := Color("#9fd9e6")
const GEM_NEUTRAL := Color("#c9b08a")
const PAD_RATIO := 0.18
const FRAME_SLACK := 0.04
const NO_CELL := Vector2i(-1, -1)

class TokenData:
	extends RefCounted
	var type: int = 0
	var offset_x: float = 0.0
	var offset_y: float = 0.0
	var scale_f: float = 1.0
	var alpha: float = 1.0
	var glow: float = 0.0


var logic: BoardLogic
var tokens: Dictionary = {}      # Vector2i(col, row) -> TokenData
var _cell := 84.0
var _pad := 15.0
var _origin := Vector2.ZERO
var _board_size := Vector2.ZERO
var _frame_rect := Rect2()
var _frame_style: StyleBoxFlat
var _line_style: StyleBoxFlat
var _recess_style: StyleBoxFlat
var _socket_styles: Array[StyleBoxFlat] = []
var _shape_cache: Dictionary = {}
var _cursor := Vector2i(3, 3)
var _selected := NO_CELL
var _interactive := false
var _hints: Array = []           # Array of [Vector2i, Vector2i]
var _hero_emblem := "knight"
var _accent := Color("#77d26d")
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
	custom_minimum_size = Vector2(560, 560)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	focus_mode = Control.FOCUS_NONE
	_rng.seed = 90210
	_build_shapes()
	resized.connect(_rebuild_geometry)
	_rebuild_geometry()


func configure(emblem: String, accent: Color) -> void:
	_hero_emblem = emblem
	_accent = accent
	queue_redraw()


func bind_logic(l: BoardLogic) -> void:
	logic = l
	sync_instant()


func _rebuild_geometry() -> void:
	if size.x <= 10.0 or size.y <= 10.0:
		return
	var avail_w := maxf(1.0, size.x - 12.0)
	var avail_h := maxf(1.0, size.y - 8.0)
	var span_x := float(BoardLogic.COLS) + PAD_RATIO * 2.0 + FRAME_SLACK
	var span_y := float(BoardLogic.ROWS) + PAD_RATIO * 2.0 + FRAME_SLACK
	_cell = minf(avail_w / span_x, avail_h / span_y)
	_pad = _cell * PAD_RATIO
	_board_size = Vector2(_cell * float(BoardLogic.COLS), _cell * float(BoardLogic.ROWS))
	_origin = Vector2((size.x - _board_size.x) * 0.5, (size.y - _board_size.y) * 0.5)
	_frame_rect = Rect2(_origin - Vector2(_pad, _pad), _board_size + Vector2(_pad * 2.0, _pad * 2.0))
	_frame_style = GrimUI.make_style(Color(0.075, 0.058, 0.069, 0.985), Color(0.52, 0.39, 0.22, 0.98), 2, 14, 0, 0, true)
	_frame_style.shadow_size = 22
	_frame_style.shadow_offset = Vector2(0, 9)
	_frame_style.shadow_color = Color(0, 0, 0, 0.6)
	_line_style = GrimUI.make_style(Color.TRANSPARENT, Color(0.85, 0.66, 0.34, 0.24), 1, 10)
	_recess_style = GrimUI.make_style(Color(0.033, 0.028, 0.041, 1.0), Color(0.33, 0.25, 0.16, 0.95), 2, 8)
	var rad := int(clampf(_cell * 0.16, 4.0, 14.0))
	_socket_styles.clear()
	_socket_styles.append(GrimUI.make_style(Color(0.029, 0.024, 0.035, 1.0), Color(0.33, 0.25, 0.16, 0.42), 1, rad))
	_socket_styles.append(GrimUI.make_style(Color(0.037, 0.030, 0.044, 1.0), Color(0.35, 0.27, 0.17, 0.46), 1, rad))
	queue_redraw()


func _new_token(type: int) -> TokenData:
	var td := TokenData.new()
	td.type = type
	return td


func sync_instant(l: BoardLogic = null) -> void:
	if l != null:
		logic = l
	tokens.clear()
	_flash_runs.clear()
	_glow_active = false
	_glow_level = 0.0
	_hints.clear()
	_selected = NO_CELL
	_bursts.clear()
	_rings.clear()
	if logic != null and logic.grid.size() >= BoardLogic.ROWS:
		for r in BoardLogic.ROWS:
			for c in BoardLogic.COLS:
				var t: int = int(logic.grid[r][c])
				if t != BoardLogic.EMPTY:
					tokens[Vector2i(c, r)] = _new_token(t)
	queue_redraw()


func set_interactive(value: bool) -> void:
	_interactive = value
	if not value:
		_selected = NO_CELL
		_hints.clear()
	queue_redraw()


func set_hints(swaps: Array) -> void:
	_hints.clear()
	if swaps != null:
		for entry in swaps:
			if entry is Array and entry.size() >= 2:
				var a = entry[0]
				var b = entry[1]
				if a is Vector2i and b is Vector2i and _valid_cell(a) and _valid_cell(b):
					_hints.append([a, b])
	queue_redraw()


func set_selected_cell(cell: Vector2i) -> void:
	if _valid_cell(cell):
		_selected = cell
	else:
		_selected = NO_CELL
	queue_redraw()


func get_selected_cell() -> Vector2i:
	return _selected


func clear_selection() -> void:
	_selected = NO_CELL
	queue_redraw()


func get_cursor_cell() -> Vector2i:
	return _cursor


func set_cursor_cell(cell: Vector2i) -> void:
	_cursor = Vector2i(clampi(cell.x, 0, BoardLogic.COLS - 1), clampi(cell.y, 0, BoardLogic.ROWS - 1))
	queue_redraw()


func move_cursor(delta: Vector2i) -> void:
	_cursor = Vector2i(
		posmod(_cursor.x + delta.x, BoardLogic.COLS),
		posmod(_cursor.y + delta.y, BoardLogic.ROWS)
	)
	Audio.hover()
	queue_redraw()


func activate_cell(cell: Vector2i) -> void:
	if not _interactive or not _valid_cell(cell):
		return
	if _selected == NO_CELL:
		_selected = cell
		Audio.sfx("click", -14.0)
		queue_redraw()
		return
	if cell == _selected:
		_selected = NO_CELL
		Audio.sfx("click", -16.0)
		queue_redraw()
		return
	var diff := cell - _selected
	if absi(diff.x) + absi(diff.y) == 1:
		var from_cell := _selected
		_selected = NO_CELL
		queue_redraw()
		swap_requested.emit(from_cell, cell)
		return
	_selected = cell
	Audio.sfx("click", -14.0)
	queue_redraw()


func activate_cursor() -> void:
	activate_cell(_cursor)


func shake(amount: float = 8.0, duration: float = 0.3) -> void:
	_shake_base = amount
	_shake_amp = amount
	_shake_time = duration
	_shake_dur = duration


func _cell_center(col: int, row: int, offset_y: float = 0.0) -> Vector2:
	return _origin + Vector2((float(col) + 0.5) * _cell, (float(row) + 0.5) * _cell + offset_y)


func _cell_at(pos: Vector2) -> Vector2i:
	var local := pos - _origin
	if local.x < 0.0 or local.y < 0.0 or local.x >= _board_size.x or local.y >= _board_size.y:
		return NO_CELL
	return Vector2i(
		clampi(int(local.x / _cell), 0, BoardLogic.COLS - 1),
		clampi(int(local.y / _cell), 0, BoardLogic.ROWS - 1)
	)


func _valid_cell(cell: Vector2i) -> bool:
	return cell.x >= 0 and cell.x < BoardLogic.COLS and cell.y >= 0 and cell.y < BoardLogic.ROWS


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		if _interactive:
			var cell := _cell_at(event.position)
			if _valid_cell(cell) and cell != _cursor:
				_cursor = cell
				Audio.hover()
				queue_redraw()
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		if _interactive:
			var cell := _cell_at(event.position)
			if _valid_cell(cell):
				accept_event()
				activate_cell(cell)


## Slides the gems at `a` and `b` into each other's cells. When valid, the token
## mapping is swapped at the end so it matches the already-mutated logic grid.
## When invalid, both gems nudge toward each other and bounce back (rejected).
func animate_swap(a: Vector2i, b: Vector2i, valid: bool = true) -> void:
	if a == b or not _valid_cell(a) or not _valid_cell(b):
		return
	if not tokens.has(a) or not tokens.has(b):
		return
	var ta: TokenData = tokens[a]
	var tb: TokenData = tokens[b]
	if ta == tb:
		return
	var d := Vector2(float(b.x - a.x), float(b.y - a.y)) * _cell
	var perp := Vector2(-d.y, d.x)
	if perp.length_squared() > 0.0001:
		perp = perp.normalized()
	else:
		perp = Vector2.UP
	ta.offset_x = 0.0
	ta.offset_y = 0.0
	tb.offset_x = 0.0
	tb.offset_y = 0.0
	ta.scale_f = 1.0
	tb.scale_f = 1.0
	if valid:
		Audio.sfx("drop", -15.0)
		var arc := _cell * 0.22
		var lift := _cell * 0.05
		var dur := 0.18
		var tw := create_tween()
		tw.tween_method(
			Callable(self, "_swap_step").bind(ta, tb, d, perp, arc, lift),
			0.0, 1.0, dur
		).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		await tw.finished
		ta.offset_x = 0.0
		ta.offset_y = 0.0
		tb.offset_x = 0.0
		tb.offset_y = 0.0
		ta.scale_f = 1.0
		tb.scale_f = 1.0
		if tokens.get(a) == ta and tokens.get(b) == tb:
			tokens[a] = tb
			tokens[b] = ta
		queue_redraw()
	else:
		Audio.sfx("error", -12.0)
		var arc2 := _cell * 0.10
		var dur2 := 0.22
		var tw2 := create_tween()
		tw2.tween_method(
			Callable(self, "_reject_step").bind(ta, tb, d, perp, arc2),
			0.0, 1.0, dur2
		)
		await tw2.finished
		ta.offset_x = 0.0
		ta.offset_y = 0.0
		tb.offset_x = 0.0
		tb.offset_y = 0.0
		ta.scale_f = 1.0
		tb.scale_f = 1.0
		queue_redraw()


func _swap_step(t: float, ta: TokenData, tb: TokenData, d: Vector2, perp: Vector2, arc: float, lift: float) -> void:
	var tc := clampf(t, 0.0, 1.0)
	var s := sin(PI * tc)
	ta.offset_x = d.x * tc + perp.x * arc * s
	ta.offset_y = d.y * tc + perp.y * arc * s - lift * s
	tb.offset_x = -d.x * tc - perp.x * arc * s
	tb.offset_y = -d.y * tc - perp.y * arc * s - lift * s
	ta.scale_f = 1.0 + 0.10 * s
	tb.scale_f = 1.0 + 0.10 * s


func _reject_step(t: float, ta: TokenData, tb: TokenData, d: Vector2, perp: Vector2, arc: float) -> void:
	var tc := clampf(t, 0.0, 1.0)
	var s := sin(PI * tc)
	var nudge := 0.36 * s
	ta.offset_x = d.x * nudge + perp.x * arc * s
	ta.offset_y = d.y * nudge + perp.y * arc * s
	tb.offset_x = -d.x * nudge - perp.x * arc * s
	tb.offset_y = -d.y * nudge - perp.y * arc * s
	ta.scale_f = 1.0 + 0.04 * s
	tb.scale_f = 1.0 + 0.04 * s


## Highlights every cell of every matched run and draws gem-coloured energy
## beams along each run while pulsing the global glow. Caller clears afterwards
## via clear_cells() (which resets all flashes and glow).
func flash_matches(runs: Array, duration: float = 0.30) -> void:
	_flash_runs = runs.duplicate(true) if runs != null else []
	_glow_active = true
	_glow_level = 0.0
	for run in _flash_runs:
		if not (run is Dictionary):
			continue
		var cells: Array = run.get("cells", [])
		var gtype: int = int(run.get("type", 0))
		for cell in cells:
			if cell is Vector2i and tokens.has(cell):
				var td: TokenData = tokens[cell]
				td.glow = 1.0
		if not cells.is_empty():
			var sum := Vector2.ZERO
			var count := 0
			for cell in cells:
				if cell is Vector2i:
					sum += _cell_center(cell.x, cell.y)
					count += 1
			if count > 0:
				_spawn_ring(sum / float(count), _gem_color(gtype).lightened(0.22), _cell * 0.36)
	var hold := maxf(0.05, duration)
	var tw := create_tween()
	tw.tween_property(self, "_glow_level", 1.0, hold * 0.45).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(self, "_glow_level", 0.82, hold * 0.55)
	await tw.finished


## Clears the given cells: bursts their gem colours, shrinks and fades the gems,
## then removes them from the token map. The caller has already emptied them
## from BoardLogic.
func clear_cells(cells: Array) -> void:
	_flash_runs.clear()
	_glow_active = false
	_glow_level = 0.0
	for key in tokens:
		var t: TokenData = tokens[key]
		t.glow = 0.0
	var tw := create_tween().set_parallel(true)
	var any := false
	for cell in cells:
		if not (cell is Vector2i):
			continue
		var v: Vector2i = cell
		if not tokens.has(v):
			continue
		var td: TokenData = tokens[v]
		var col := _gem_color(td.type)
		var center := _cell_center(v.x, v.y)
		_spawn_burst(center, col, 13)
		_spawn_ring(center, col.lightened(0.2), _cell * 0.30)
		tw.tween_property(td, "scale_f", 0.0, 0.20).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
		tw.tween_property(td, "alpha", 0.0, 0.18)
		tw.tween_property(td, "offset_y", -_cell * 0.08, 0.18).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		any = true
	Audio.sfx("hit", -10.0)
	if not any:
		queue_redraw()
		return
	await tw.finished
	for cell in cells:
		if cell is Vector2i:
			tokens.erase(cell)
	queue_redraw()


## Must be called AFTER BoardLogic.apply_gravity() and BoardLogic.fill_empty()
## (and after clear_cells()). Surviving tokens keep their relative order and
## drop to the bottom of each column; freshly filled cells fall in from above.
func animate_settle() -> void:
	if logic == null or logic.grid.size() < BoardLogic.ROWS:
		return
	var max_total := 0.0
	for c in BoardLogic.COLS:
		var surv: Array = []
		for r in BoardLogic.ROWS:
			var old_key := Vector2i(c, r)
			if tokens.has(old_key):
				surv.append([r, tokens[old_key]])
		surv.sort_custom(func(x, y): return int(x[0]) < int(y[0]))
		for r in BoardLogic.ROWS:
			tokens.erase(Vector2i(c, r))
		var n := mini(surv.size(), BoardLogic.ROWS)
		var top_new := BoardLogic.ROWS - n
		for i in n:
			var new_row := top_new + i
			var old_row: int = int(surv[i][0])
			var td: TokenData = surv[i][1]
			tokens[Vector2i(c, new_row)] = td
			var gtype: int = int(logic.grid[new_row][c])
			if gtype != BoardLogic.EMPTY:
				td.type = gtype
			td.offset_x = 0.0
			td.alpha = 1.0
			td.glow = 0.0
			var dist := new_row - old_row
			if dist > 0:
				td.offset_y = -float(dist) * _cell
				td.scale_f = 1.0
				var dur := 0.10 + 0.048 * float(dist)
				var tw := create_tween()
				tw.tween_property(td, "offset_y", 0.0, dur).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
				tw.tween_property(td, "scale_f", 1.0, 0.085).from(1.06).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
				max_total = maxf(max_total, dur + 0.085)
			else:
				td.offset_y = 0.0
				td.scale_f = 1.0
		if top_new > 0:
			var start_rows := float(top_new) + 1.15
			var fall_dur := 0.12 + 0.036 * start_rows
			for nr in top_new:
				var gtype2: int = int(logic.grid[nr][c])
				if gtype2 == BoardLogic.EMPTY:
					continue
				var td2 := _new_token(gtype2)
				td2.offset_y = -start_rows * _cell
				tokens[Vector2i(c, nr)] = td2
				var delay := 0.016 * float(nr) + 0.012 * float(c % 3)
				var tw2 := create_tween()
				if delay > 0.0:
					tw2.tween_interval(delay)
				tw2.tween_property(td2, "offset_y", 0.0, fall_dur).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
				tw2.tween_property(td2, "scale_f", 1.0, 0.085).from(1.07).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
				max_total = maxf(max_total, delay + fall_dur + 0.085)
	if max_total > 0.0:
		await get_tree().create_timer(max_total + 0.02).timeout
		if not is_inside_tree():
			return
	for key in tokens:
		var td3: TokenData = tokens[key]
		td3.offset_x = 0.0
		td3.offset_y = 0.0
		td3.scale_f = 1.0
	queue_redraw()


## Called after BoardLogic.reset() (or any shuffle of the grid): fades the old
## gems out, rebuilds instantly from logic, then pops the new gems in.
func animate_shuffle() -> void:
	if not tokens.is_empty():
		var out_tw := create_tween().set_parallel(true)
		for key in tokens:
			var td: TokenData = tokens[key]
			out_tw.tween_property(td, "scale_f", 0.0, 0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
			out_tw.tween_property(td, "alpha", 0.0, 0.15)
		await out_tw.finished
		if not is_inside_tree():
			return
	sync_instant(logic)
	if tokens.is_empty():
		return
	Audio.sfx("drop", -16.0)
	for key in tokens:
		var td2: TokenData = tokens[key]
		td2.scale_f = 0.05
		td2.alpha = 0.0
	var in_tw := create_tween().set_parallel(true)
	for key in tokens:
		var k: Vector2i = key
		var td3: TokenData = tokens[key]
		var delay := 0.0035 * float(k.x + k.y)
		in_tw.tween_property(td3, "scale_f", 1.0, 0.18).set_delay(delay).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		in_tw.tween_property(td3, "alpha", 1.0, 0.12).set_delay(delay)
	await in_tw.finished
	if not is_inside_tree():
		return
	for key in tokens:
		var td4: TokenData = tokens[key]
		td4.scale_f = 1.0
		td4.alpha = 1.0
	queue_redraw()


# ---------------------------------------------------------------------------
# Gem palette, shapes and motifs
# ---------------------------------------------------------------------------

func _gem_color(type: int) -> Color:
	match type:
		1:
			return GEM_RUBY
		2:
			return GEM_TOPAZ
		3:
			return GEM_EMERALD
		4:
			return GEM_SAPPHIRE
		5:
			return GEM_AMETHYST
		6:
			return GEM_MOON
		_:
			return GEM_NEUTRAL


func _c(col: Color, a: float) -> Color:
	return Color(col.r, col.g, col.b, clampf(col.a * a, 0.0, 1.0))


func _build_shapes() -> void:
	_shape_cache.clear()
	# 1 Ruby / Ember: rhombus (diamond) cut.
	_shape_cache[1] = PackedVector2Array([
		Vector2(0.0, -1.0), Vector2(0.84, 0.0), Vector2(0.0, 1.0), Vector2(-0.84, 0.0),
	])
	# 2 Topaz / Sun: round brilliant.
	var circle := PackedVector2Array()
	for i in 16:
		var a := -PI * 0.5 + TAU * float(i) / 16.0
		circle.append(Vector2(cos(a), sin(a)))
	_shape_cache[2] = circle
	# 3 Emerald / Verdant: flat-top hexagon.
	var hex := PackedVector2Array()
	for i in 6:
		var ah := TAU * float(i) / 6.0
		hex.append(Vector2(cos(ah), sin(ah)))
	_shape_cache[3] = hex
	# 4 Sapphire / Tide: shield / cushion cut.
	_shape_cache[4] = PackedVector2Array([
		Vector2(-0.86, -0.70), Vector2(-0.56, -0.92), Vector2(0.56, -0.92), Vector2(0.86, -0.70),
		Vector2(0.90, 0.05), Vector2(0.68, 0.58), Vector2(0.0, 0.98), Vector2(-0.68, 0.58), Vector2(-0.90, 0.05),
	])
	# 5 Amethyst / Violet: octagon cut (flat on the four cardinal sides).
	var oct := PackedVector2Array()
	for i in 8:
		var ao := PI * 0.125 + TAU * float(i) / 8.0
		oct.append(Vector2(cos(ao), sin(ao)) * 0.98)
	_shape_cache[5] = oct
	# 6 Moon / Silver-Ice: teardrop / kite cut.
	_shape_cache[6] = PackedVector2Array([
		Vector2(0.0, -1.0), Vector2(0.40, -0.56), Vector2(0.76, -0.04), Vector2(0.80, 0.40),
		Vector2(0.54, 0.78), Vector2(0.0, 0.98), Vector2(-0.54, 0.78), Vector2(-0.80, 0.40),
		Vector2(-0.76, -0.04), Vector2(-0.40, -0.56),
	])


func _gem_poly(type: int, center: Vector2, r: float) -> PackedVector2Array:
	if _shape_cache.is_empty():
		_build_shapes()
	var unit: PackedVector2Array = _shape_cache.get(type, _shape_cache[1])
	var out := PackedVector2Array()
	out.resize(unit.size())
	for i in unit.size():
		out[i] = center + unit[i] * r
	return out


func _closed_poly(pts: PackedVector2Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p in pts:
		out.append(p)
	if pts.size() > 0:
		out.append(pts[0])
	return out


# ---------------------------------------------------------------------------
# Particles
# ---------------------------------------------------------------------------

func _spawn_burst(center: Vector2, color: Color, amount: int) -> void:
	for i in amount:
		var ang := _rng.randf_range(0.0, TAU)
		var speed := _rng.randf_range(_cell * 1.5, _cell * 4.6)
		var tint := color
		var roll := _rng.randf()
		if roll > 0.72:
			tint = color.lerp(Color.WHITE, 0.55)
		elif roll < 0.25:
			tint = color.darkened(0.28)
		_bursts.append({
			"pos": center + Vector2(cos(ang), sin(ang)) * _cell * _rng.randf_range(0.04, 0.30),
			"vel": Vector2(cos(ang), sin(ang) - 0.55) * speed,
			"life": _rng.randf_range(0.36, 0.74),
			"size": _rng.randf_range(_cell * 0.04, _cell * 0.105),
			"rot": _rng.randf_range(0.0, TAU),
			"vrot": _rng.randf_range(-8.0, 8.0),
			"color": tint,
			"diamond": _rng.randf() > 0.48,
		})


func _spawn_ring(center: Vector2, color: Color, radius: float) -> void:
	_rings.append({"pos": center, "color": color, "r": radius, "life": 0.34, "max": 0.34})


func _process(delta: float) -> void:
	_time += delta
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
	if _shake_time > 0.0:
		_shake_time = maxf(0.0, _shake_time - delta)
		_shake_amp = _shake_base * (_shake_time / maxf(0.001, _shake_dur))
	queue_redraw()


# ---------------------------------------------------------------------------
# Drawing
# ---------------------------------------------------------------------------

func _draw() -> void:
	if _cell <= 1.0 or _frame_style == null:
		_rebuild_geometry()
	if _frame_style == null or _cell <= 1.0:
		return
	var shake_off := Vector2.ZERO
	if _shake_time > 0.0:
		shake_off = Vector2(_rng.randf_range(-1.0, 1.0), _rng.randf_range(-1.0, 1.0)) * _shake_amp
	draw_set_transform(shake_off, 0.0, Vector2.ONE)
	_draw_frame()
	_draw_sockets()
	_draw_runs()
	_draw_tokens()
	_draw_runs_overlay()
	_draw_hints()
	_draw_cursor()
	_draw_selection()
	_draw_particles()
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw_frame() -> void:
	draw_style_box(_frame_style, _frame_rect)
	if _line_style != null:
		draw_style_box(_line_style, _frame_rect.grow(-5.0))
	# Recessed well.
	var recess := Rect2(_origin - Vector2(_pad * 0.42, _pad * 0.42), _board_size + Vector2(_pad * 0.84, _pad * 0.84))
	draw_style_box(_recess_style, recess)
	# Stone inlay lines along cell boundaries.
	for c in range(1, BoardLogic.COLS):
		var x := _origin.x + float(c) * _cell
		draw_line(Vector2(x, _origin.y), Vector2(x, _origin.y + _board_size.y), Color(0.0, 0.0, 0.0, 0.30), 1.5)
	for r in range(1, BoardLogic.ROWS):
		var y := _origin.y + float(r) * _cell
		draw_line(Vector2(_origin.x, y), Vector2(_origin.x + _board_size.x, y), Color(0.0, 0.0, 0.0, 0.26), 1.5)
	# Outer gold line and corner brackets.
	GrimUI.draw_corner_brackets(self, _frame_rect.grow(-4.0), GrimUI.with_alpha(GrimUI.C_GOLD, 0.85), _pad * 0.7, 2.0)
	for corner in [
		_frame_rect.position + Vector2(_pad * 0.42, _pad * 0.42),
		Vector2(_frame_rect.end.x - _pad * 0.42, _frame_rect.position.y + _pad * 0.42),
		_frame_rect.position + Vector2(_pad * 0.42, _frame_rect.size.y - _pad * 0.42),
		_frame_rect.end - Vector2(_pad * 0.42, _pad * 0.42),
	]:
		draw_circle(corner, maxf(2.0, _pad * 0.11), Color(0.72, 0.55, 0.3, 0.9))
		draw_circle(corner - Vector2(0.6, 0.6), maxf(0.8, _pad * 0.035), Color(1.0, 0.9, 0.68, 0.75))
	# Diamond ornaments along the frame edges.
	var top_y := _frame_rect.position.y + _pad * 0.5
	var bottom_y := _frame_rect.end.y - _pad * 0.5
	var left_x := _frame_rect.position.x + _pad * 0.5
	var right_x := _frame_rect.end.x - _pad * 0.5
	for c in BoardLogic.COLS:
		var ox := _origin.x + (float(c) + 0.5) * _cell
		GrimUI.draw_diamond(self, Vector2(ox, top_y), maxf(2.0, _pad * 0.12), Color(0.72, 0.55, 0.3, 0.55))
		GrimUI.draw_diamond(self, Vector2(ox, bottom_y), maxf(1.6, _pad * 0.085), Color(0.72, 0.55, 0.3, 0.38))
	for r in BoardLogic.ROWS:
		var oy := _origin.y + (float(r) + 0.5) * _cell
		GrimUI.draw_diamond(self, Vector2(left_x, oy), maxf(1.6, _pad * 0.085), Color(0.72, 0.55, 0.3, 0.42))
		GrimUI.draw_diamond(self, Vector2(right_x, oy), maxf(1.6, _pad * 0.085), Color(0.72, 0.55, 0.3, 0.42))


func _draw_sockets() -> void:
	if _socket_styles.size() < 2:
		return
	for r in BoardLogic.ROWS:
		for c in BoardLogic.COLS:
			var center := _cell_center(c, r)
			var inset := _cell * 0.075
			var half := _cell * 0.5 - inset
			var rect := Rect2(center - Vector2(half, half), Vector2(half * 2.0, half * 2.0))
			var sb: StyleBoxFlat = _socket_styles[(r + c) & 1]
			draw_style_box(sb, rect)
			# Recessed bevel: shadow along top/left, faint glint along bottom/right.
			var rad := _cell * 0.15
			var inner := rect.grow(-maxf(1.5, _cell * 0.035))
			var sh := Color(0.0, 0.0, 0.0, 0.38)
			var hi := Color(1.0, 0.86, 0.62, 0.07)
			var ix0 := inner.position.x + rad * 0.7
			var ix1 := inner.end.x - rad * 0.7
			var iy0 := inner.position.y + rad * 0.7
			var iy1 := inner.end.y - rad * 0.7
			draw_line(Vector2(ix0, inner.position.y), Vector2(ix1, inner.position.y), sh, maxf(1.5, _cell * 0.032), true)
			draw_line(Vector2(inner.position.x, iy0), Vector2(inner.position.x, iy1), sh, maxf(1.2, _cell * 0.024), true)
			draw_line(Vector2(ix0, inner.end.y), Vector2(ix1, inner.end.y), hi, maxf(1.0, _cell * 0.022), true)
			draw_line(Vector2(inner.end.x, iy0), Vector2(inner.end.x, iy1), hi, maxf(1.0, _cell * 0.018), true)


func _draw_runs() -> void:
	if not _glow_active or _flash_runs.is_empty():
		return
	var level := clampf(maxf(0.15, _glow_level), 0.0, 1.2)
	for run in _flash_runs:
		if not (run is Dictionary):
			continue
		var cells: Array = run.get("cells", [])
		if cells.is_empty():
			continue
		var gtype: int = int(run.get("type", 0))
		var base := _gem_color(gtype)
		var bright := base.lightened(0.38)
		# Find the farthest pair of cells in the run for the beam span.
		var p1 := _cell_center(cells[0].x, cells[0].y)
		var p2 := p1
		var best := -1.0
		for i in cells.size():
			var ci: Vector2i = cells[i]
			var ai := _cell_center(ci.x, ci.y)
			for j in range(i + 1, cells.size()):
				var cj: Vector2i = cells[j]
				var aj := _cell_center(cj.x, cj.y)
				var d2 := ai.distance_squared_to(aj)
				if d2 > best:
					best = d2
					p1 = ai
					p2 = aj
		if best > 0.0:
			var dirv := (p2 - p1).normalized()
			var ext := _cell * 0.28
			var q1 := p1 - dirv * ext
			var q2 := p2 + dirv * ext
			draw_line(q1, q2, _c(base, 0.15 * level), _cell * 0.86, true)
			draw_line(q1, q2, _c(bright, 0.40 * level), _cell * 0.34, true)
			draw_line(q1, q2, Color(1.0, 1.0, 1.0, 0.42 * level), maxf(1.5, _cell * 0.055), true)
		for cell in cells:
			if not (cell is Vector2i):
				continue
			var v: Vector2i = cell
			var ctr := _cell_center(v.x, v.y)
			draw_arc(ctr, _cell * 0.44, 0.0, TAU, 28, _c(bright, 0.60 * level), maxf(2.0, _cell * 0.05), true)
			draw_arc(ctr, _cell * 0.50, 0.0, TAU, 28, _c(base, 0.30 * level), maxf(1.5, _cell * 0.035), true)


## Bright energy core + travelling pulses drawn on top of the glowing gems.
func _draw_runs_overlay() -> void:
	if not _glow_active or _flash_runs.is_empty():
		return
	var level := clampf(maxf(0.15, _glow_level), 0.0, 1.2)
	for run in _flash_runs:
		if not (run is Dictionary):
			continue
		var cells: Array = run.get("cells", [])
		if cells.is_empty():
			continue
		var gtype: int = int(run.get("type", 0))
		var base := _gem_color(gtype)
		var bright := base.lightened(0.45)
		var p1 := _cell_center(cells[0].x, cells[0].y)
		var p2 := p1
		var best := -1.0
		for i in cells.size():
			var ci: Vector2i = cells[i]
			var ai := _cell_center(ci.x, ci.y)
			for j in range(i + 1, cells.size()):
				var cj: Vector2i = cells[j]
				var aj := _cell_center(cj.x, cj.y)
				var d2 := ai.distance_squared_to(aj)
				if d2 > best:
					best = d2
					p1 = ai
					p2 = aj
		if best <= 0.0:
			continue
		var dirv := (p2 - p1).normalized()
		var ext := _cell * 0.30
		var q1 := p1 - dirv * ext
		var q2 := p2 + dirv * ext
		draw_line(q1, q2, _c(bright, 0.30 * level), maxf(2.0, _cell * 0.11), true)
		draw_line(q1, q2, Color(1.0, 1.0, 1.0, 0.55 * level), maxf(1.5, _cell * 0.042), true)
		var travel := fposmod(_time * 1.1, 1.0)
		for k in 3:
			var t := fposmod(travel + float(k) / 3.0, 1.0)
			var pp := q1.lerp(q2, t)
			draw_circle(pp, _cell * 0.12, _c(bright, 0.45 * level))
			draw_circle(pp, _cell * 0.06, Color(1.0, 1.0, 1.0, 0.85 * level))


func _draw_tokens() -> void:
	for key in tokens:
		var k: Vector2i = key
		var td: TokenData = tokens[key]
		if td.scale_f <= 0.01 or td.alpha <= 0.01:
			continue
		var center := _cell_center(k.x, k.y) + Vector2(td.offset_x, td.offset_y)
		var radius := _cell * 0.435 * td.scale_f
		var glow := clampf(td.glow * maxf(0.2, _glow_level), 0.0, 1.2)
		_draw_gem(center, td.type, radius, td.alpha, glow)


func _draw_gem(center: Vector2, type: int, r: float, alpha: float, glow: float = 0.0) -> void:
	if r <= 0.5 or alpha <= 0.01:
		return
	var a := clampf(alpha, 0.0, 1.0)
	var base := _gem_color(type)
	if glow > 0.01:
		var gc := base.lightened(0.25)
		draw_colored_polygon(_gem_poly(type, center, r * 1.18), _c(gc, 0.16 * a * glow))
		draw_colored_polygon(_gem_poly(type, center, r * 1.06), _c(gc, 0.14 * a * glow))
	var outer := _gem_poly(type, center, r)
	# Drop shadow.
	var shadow := PackedVector2Array()
	shadow.resize(outer.size())
	for i in outer.size():
		shadow[i] = center + Vector2(r * 0.02, r * 0.13) + (outer[i] - center) * 1.02
	draw_colored_polygon(shadow, Color(0.0, 0.0, 0.0, 0.46 * a))
	# Dark cut rim and slightly inset face.
	draw_colored_polygon(outer, _c(base.darkened(0.62), a))
	var face := _gem_poly(type, center, r * 0.90)
	draw_colored_polygon(face, _c(base.darkened(0.22), a))
	# Crown facets: triangular bevels between rim face and inner table.
	var inner := _gem_poly(type, center, r * 0.90 * 0.56)
	var n := mini(face.size(), inner.size())
	var light := Vector2(-0.62, -0.78)
	for i in n:
		var p0: Vector2 = face[i]
		var p1: Vector2 = face[(i + 1) % n]
		var mid := (p0 + p1) * 0.5 - center
		var d := 0.0
		if mid.length_squared() > 0.0001:
			d = mid.normalized().dot(light)
		var tri_col: Color
		if d >= 0.0:
			tri_col = _c(base.lightened(0.10 + 0.28 * d), a * 0.96)
		else:
			tri_col = _c(base.darkened(0.08 + 0.34 * (-d)), a * 0.96)
		draw_colored_polygon(PackedVector2Array([p0, p1, inner[i]]), tri_col)
	# Table facet.
	var table_col := base.lightened(0.14)
	draw_colored_polygon(inner, _c(table_col, a))
	draw_polyline(_closed_poly(inner), Color(1.0, 1.0, 1.0, 0.10 * a), maxf(1.0, r * 0.024), true)
	# Crisp bevel edges catching the upper-left light.
	var edge_w := maxf(1.0, r * 0.042)
	for i in n:
		var p0: Vector2 = face[i]
		var p1: Vector2 = face[(i + 1) % n]
		var mid := (p0 + p1) * 0.5 - center
		var d := 0.0
		if mid.length_squared() > 0.0001:
			d = mid.normalized().dot(light)
		if d > 0.30:
			draw_line(p0, p1, Color(1.0, 1.0, 1.0, (d - 0.30) * 0.62 * a), edge_w, true)
		elif d < -0.30:
			draw_line(p0, p1, Color(0.0, 0.0, 0.0, (-d - 0.30) * 0.55 * a), edge_w, true)
	# Engraved centre mark / icon.
	_draw_gem_motif(center, r, type, base, a)
	# Specular glints.
	draw_circle(center + Vector2(-r * 0.30, -r * 0.36), r * 0.075, Color(1.0, 1.0, 1.0, 0.62 * a))
	draw_circle(center + Vector2(-r * 0.41, -r * 0.20), r * 0.036, Color(1.0, 1.0, 1.0, 0.40 * a))
	if glow > 0.01:
		var gc2 := base.lightened(0.30)
		draw_arc(center, r * 0.99, 0.0, TAU, 36, _c(gc2, 0.85 * a * glow), maxf(2.0, r * 0.10), true)
		draw_arc(center, r * 1.14, 0.0, TAU, 36, _c(gc2, 0.32 * a * glow), maxf(1.5, r * 0.055), true)


func _draw_gem_motif(center: Vector2, r: float, type: int, base: Color, a: float) -> void:
	var ink := _c(base.darkened(0.74), 0.88 * a)
	var lite := _c(base.lightened(0.55), 0.90 * a)
	match type:
		1:
			# Ember: flame crest.
			GrimSigils.draw_icon(self, center + Vector2(0.0, r * 0.02), r * 0.36, "flame", ink, lite)
		2:
			# Sun: brilliant sun seal.
			GrimSigils.draw_icon(self, center, r * 0.36, "sun", ink, lite)
		3:
			# Verdant: leaf crest with midrib.
			var pts := PackedVector2Array()
			var steps := 8
			for i in range(steps + 1):
				var t := float(i) / float(steps)
				var bulge := sin(PI * t)
				pts.append(center + Vector2(bulge * r * 0.26, r * 0.44 - t * r * 0.88))
			for i in range(1, steps):
				var t2 := 1.0 - float(i) / float(steps)
				var bulge2 := sin(PI * t2)
				pts.append(center + Vector2(-bulge2 * r * 0.26, r * 0.44 - t2 * r * 0.88))
			draw_colored_polygon(pts, ink)
			draw_line(center + Vector2(0.0, r * 0.48), center + Vector2(0.0, -r * 0.36), lite, maxf(1.2, r * 0.05), true)
			draw_line(center + Vector2(0.0, r * 0.44), center + Vector2(r * 0.12, r * 0.58), ink, maxf(1.2, r * 0.055), true)
		4:
			# Tide: shield crest.
			GrimSigils.draw_icon(self, center + Vector2(0.0, r * 0.01), r * 0.37, "shield", ink, lite)
		5:
			# Amethyst: four-point star facet mark.
			draw_colored_polygon(PackedVector2Array([
				center + Vector2(0.0, -r * 0.48), center + Vector2(r * 0.15, 0.0),
				center + Vector2(0.0, r * 0.48), center + Vector2(-r * 0.15, 0.0),
			]), ink)
			draw_colored_polygon(PackedVector2Array([
				center + Vector2(-r * 0.46, 0.0), center + Vector2(0.0, -r * 0.14),
				center + Vector2(r * 0.46, 0.0), center + Vector2(0.0, r * 0.14),
			]), ink)
			GrimUI.draw_diamond(self, center, r * 0.11, lite)
		6:
			# Moon: crescent with a small star in its cradle.
			draw_arc(center + Vector2(r * 0.04, 0.0), r * 0.34, PI * 0.25, PI * 1.75, 22, ink, maxf(1.5, r * 0.15), true)
			GrimUI.draw_diamond(self, center + Vector2(r * 0.20, -r * 0.02), r * 0.11, lite)
			GrimUI.draw_diamond(self, center + Vector2(r * 0.34, r * 0.18), r * 0.055, lite)
		_:
			GrimUI.draw_diamond(self, center, r * 0.22, ink)


func _draw_rounded_brackets(center: Vector2, half: float, radius: float, arm: float, color: Color, width: float) -> void:
	var r := minf(radius, half * 0.9)
	for sxv in [-1.0, 1.0]:
		for syv in [-1.0, 1.0]:
			var sx := float(sxv)
			var sy := float(syv)
			var arc_center := center + Vector2(sx * (half - r), sy * (half - r))
			var base_ang := atan2(sy, sx)
			var a0 := base_ang - PI * 0.25
			var a1 := base_ang + PI * 0.25
			draw_arc(arc_center, r, a0, a1, 10, color, width, true)
			var p0 := arc_center + Vector2(cos(a0), sin(a0)) * r
			var p1 := arc_center + Vector2(cos(a1), sin(a1)) * r
			var t0 := Vector2(-sin(a0), cos(a0))
			var t1 := Vector2(-sin(a1), cos(a1))
			if arm > 0.0:
				draw_line(p0, p0 + t0 * arm, color, width, true)
				draw_line(p1, p1 + t1 * arm, color, width, true)


func _draw_hints() -> void:
	if _hints.is_empty():
		return
	for i in _hints.size():
		var pair: Array = _hints[i]
		for j in mini(pair.size(), 2):
			var cell: Vector2i = pair[j]
			if not _valid_cell(cell):
				continue
			_draw_hint_cell(cell, _time * 4.4 + float(j) * 1.5 + float(i) * 0.6)


func _draw_hint_cell(cell: Vector2i, phase: float) -> void:
	var center := _cell_center(cell.x, cell.y)
	var pulse := 0.5 + 0.5 * sin(phase)
	var gold := GrimUI.C_GOLD_BRIGHT
	var half := _cell * 0.45
	# Gentle pulsing ring hugging the outside of the gem.
	var ring_r := _cell * (0.37 + 0.055 * pulse)
	draw_arc(center, ring_r, 0.0, TAU, 30, _c(gold, 0.22 + 0.34 * pulse), maxf(1.5, _cell * 0.03), true)
	draw_arc(center, ring_r + _cell * 0.065, 0.0, TAU, 30, Color(1.0, 0.82, 0.45, 0.08 + 0.12 * pulse), maxf(1.2, _cell * 0.018), true)
	# Soft highlighted cell wash.
	var wash := _cell * 0.44
	draw_rect(Rect2(center - Vector2(wash, wash), Vector2(wash * 2.0, wash * 2.0)), Color(1.0, 0.82, 0.42, 0.03 + 0.04 * pulse))
	# Rounded corner brackets.
	_draw_rounded_brackets(center, half, _cell * 0.14, _cell * 0.12, _c(gold, 0.42 + 0.45 * pulse), maxf(1.8, _cell * 0.032))
	# Pulsing diamond corner markers.
	var dcol := Color(1.0, 0.86, 0.50, 0.58 + 0.42 * pulse)
	var dsize := _cell * (0.062 + 0.016 * pulse)
	for sxv in [-1.0, 1.0]:
		for syv in [-1.0, 1.0]:
			var pos := center + Vector2(float(sxv), float(syv)) * _cell * 0.405
			GrimUI.draw_diamond(self, pos, dsize, dcol)


func _draw_cursor() -> void:
	if not _interactive or not _valid_cell(_cursor):
		return
	var center := _cell_center(_cursor.x, _cursor.y)
	var pulse := 0.5 + 0.5 * sin(_time * 4.0)
	var half := _cell * 0.44
	draw_rect(Rect2(center - Vector2(half, half), Vector2(half * 2.0, half * 2.0)), Color(1.0, 0.86, 0.55, 0.03 + 0.025 * pulse))
	var col := Color(1.0, 0.90, 0.68, 0.34 + 0.18 * pulse)
	_draw_rounded_brackets(center, half, _cell * 0.13, _cell * 0.09, col, maxf(1.5, _cell * 0.024))


func _draw_selection() -> void:
	if not _valid_cell(_selected):
		return
	var center := _cell_center(_selected.x, _selected.y)
	var pulse := 0.5 + 0.5 * sin(_time * 6.2)
	var gold := GrimUI.C_GOLD_BRIGHT
	var half := _cell * 0.455
	# Warm wash + inner glow.
	draw_rect(Rect2(center - Vector2(half, half), Vector2(half * 2.0, half * 2.0)), Color(1.0, 0.80, 0.42, 0.06 + 0.05 * pulse))
	_draw_rounded_brackets(center, half, _cell * 0.16, _cell * 0.17, _c(gold, 0.16 + 0.10 * pulse), maxf(3.0, _cell * 0.085))
	# Crisp gold brackets.
	_draw_rounded_brackets(center, half, _cell * 0.16, _cell * 0.17, _c(gold, 0.86 + 0.14 * pulse), maxf(2.0, _cell * 0.045))
	# White-hot inner core highlights.
	_draw_rounded_brackets(center, half - _cell * 0.035, _cell * 0.13, _cell * 0.10, Color(1.0, 0.97, 0.86, 0.35 + 0.25 * pulse), maxf(1.2, _cell * 0.016))
	# Small diamond studs at the corners.
	for sxv in [-1.0, 1.0]:
		for syv in [-1.0, 1.0]:
			GrimUI.draw_diamond(self, center + Vector2(float(sxv), float(syv)) * _cell * 0.40, _cell * 0.055, _c(gold, 0.82 + 0.18 * pulse))


func _draw_particles() -> void:
	for ring in _rings:
		var t: float = 1.0 - float(ring.life) / float(ring.max)
		var col: Color = ring.color
		var pos: Vector2 = ring.pos
		var rr: float = float(ring.r) + t * _cell * 0.30
		draw_arc(pos, rr, 0.0, TAU, 32, _c(col, (1.0 - t) * 0.60), maxf(1.5, _cell * 0.036 * (1.0 - t * 0.5)), true)
		draw_arc(pos, rr * 0.82, 0.0, TAU, 32, _c(col.lightened(0.3), (1.0 - t) * 0.26), maxf(1.0, _cell * 0.02), true)
	for b in _bursts:
		var life := float(b.life)
		var alpha: float = clampf(life / 0.36, 0.0, 1.0)
		var col: Color = b.color
		var s: float = float(b.size) * (0.55 + 0.45 * alpha)
		var pos: Vector2 = b.pos
		if b.diamond:
			var pts := PackedVector2Array()
			for i in 4:
				var ang: float = float(b.rot) + TAU * float(i) / 4.0
				pts.append(pos + Vector2(cos(ang), sin(ang) * 1.5) * s)
			draw_colored_polygon(pts, _c(col, alpha))
		else:
			draw_circle(pos, s * 1.8, _c(col, alpha * 0.20))
			draw_circle(pos, s * 0.72, _c(col, alpha))
			draw_circle(pos, s * 0.32, Color(1.0, 1.0, 1.0, alpha * 0.45))
