class_name BoardLogic
extends RefCounted
## Match-3 board rules shared by both sides (8x8 board, gem types 1..6, EMPTY = 0).
##
## Row 0 is the top row; gravity pulls gems down toward row ROWS - 1. The grid
## stores gem types only, with no ownership: the player and the enemy alternate
## making swaps, and whichever side is active earns every trigger produced by
## the resulting matches and cascades. Cells are always Vector2i(x=col, y=row).
##
## Public contract:
## - reset() builds a full, stable, playable board (no initial matches, at
##   least one valid swap).
## - find_matches() reports horizontal and vertical runs of 3+ in a
##   deterministic order (row-by-row horizontals, then col-by-col verticals).
## - is_valid_swap() / valid_swaps() / has_valid_move() describe legal adjacent
##   swaps on a stable board without leaving the grid changed.
## - swap_cells() swaps any two in-bounds cells; remove_cells(), apply_gravity()
##   and fill_empty() expose the individual resolution steps.
## - resolve_all() clears matches, applies gravity, refills and repeats for
##   cascades. apply_move() performs a full legal move and returns its tally.
## - clone() produces an independent deep copy of the grid and rng state.

const COLS := 8
const ROWS := 8
const EMPTY := 0
const PLAYER := 1
const ENEMY := 2
const GEM_TYPES := 6
const MIN_MATCH := 3
## Legacy direction table ([dr, dc]); find_matches scans horizontal and
## vertical axes explicitly so its output order is deterministic.
const DIRECTIONS := [[0, 1], [1, 0], [1, 1], [1, -1]]

## Safety bound for cascade resolution so a pathological rng can never hang.
const MAX_CASCADE_STEPS := 1000
## Seed-search bound for reset(); with 6 gem types a playable board is found on
## the first attempt essentially always.
const RESET_ATTEMPTS := 250

## Internal flag set by clone() so a freshly allocated blank instance skips the
## random full-board reset in _init().
static var _skip_init := false

## grid[row][col] -> gem type 0..6 (0 == EMPTY).
var grid: Array = []
## Deterministic random source for initial generation and cascade refills.
var rng: RandomNumberGenerator


func _init(p_seed: int = 0) -> void:
	rng = RandomNumberGenerator.new()
	if _skip_init:
		_skip_init = false
		return
	if p_seed != 0:
		rng.seed = p_seed
	else:
		rng.randomize()
	reset()


## Rebuilds a full 8x8 board with random gem types that has no initial matches
## and at least one valid swap. Consumes rng.
func reset() -> void:
	for _attempt in RESET_ATTEMPTS:
		_fill_constructive(false)
		if find_matches().is_empty() and has_valid_move():
			return
	# Extremely unlikely fallback: plant a guaranteed valid swap (two gems in
	# row ROWS-1 and one above the third column) and fill around it.
	for _attempt in RESET_ATTEMPTS * 2:
		_fill_constructive(true)
		if find_matches().is_empty() and has_valid_move():
			return
	# Bounded last resort: a deterministic Latin-square layout with the planted
	# swap is always full, match-free and playable.
	_fill_deterministic_playable()


## Guaranteed-valid fallback board: 6-color Latin square (no matches, no
## natural swaps) with one planted swap in the lower left.
func _fill_deterministic_playable() -> void:
	grid = []
	for r in ROWS:
		var row: Array[int] = []
		row.resize(COLS)
		for c in COLS:
			row[c] = ((r + c) % GEM_TYPES) + 1
		grid.append(row)
	grid[ROWS - 1][0] = 3
	grid[ROWS - 1][1] = 3
	grid[ROWS - 1][2] = 1
	grid[ROWS - 2][2] = 3


## Fills the board constructively, avoiding three-in-a-row horizontally and
## vertically while placing gems left-to-right, top-to-bottom. When `planted`
## is true, a known 1-swap match setup is pre-placed in the lower left.
## Diagonal matches are allowed by the rules, so they are not constrained.
func _fill_constructive(planted: bool) -> void:
	grid = []
	for r in ROWS:
		var row: Array[int] = []
		row.resize(COLS)
		grid.append(row)
	if planted:
		# Row 7: 1 1 2 ... ; row 6 col 2: 1. Swapping (2,7) with (2,6)
		# turns row 7 cols 0..2 into 1 1 1 (a 3-match).
		grid[ROWS - 1][0] = 1
		grid[ROWS - 1][1] = 1
		grid[ROWS - 1][2] = 2
		grid[ROWS - 2][2] = 1
	for r in ROWS:
		for c in COLS:
			if grid[r][c] != EMPTY:
				continue
			var forbidden_1 := 0
			var forbidden_2 := 0
			if c >= 2:
				var left: int = grid[r][c - 1]
				if left != EMPTY and left == grid[r][c - 2]:
					forbidden_1 = left
			if r >= 2:
				var above: int = grid[r - 1][c]
				if above != EMPTY and above == grid[r - 2][c]:
					forbidden_2 = above
			var t := rng.randi_range(1, GEM_TYPES)
			while t == forbidden_1 or t == forbidden_2:
				t = rng.randi_range(1, GEM_TYPES)
			grid[r][c] = t


## Independent deep copy of the grid and the rng state. Simulating on the clone
## is deterministic and never advances this board's rng.
func clone() -> BoardLogic:
	_skip_init = true
	var b := BoardLogic.new()
	var rows: Array = []
	rows.resize(ROWS)
	for r in ROWS:
		rows[r] = (grid[r] as Array).duplicate()
	b.grid = rows
	b.rng.seed = rng.seed
	b.rng.state = rng.state
	return b


## True when (row, col) lies inside the board.
func in_bounds(row: int, col: int) -> bool:
	return row >= 0 and row < ROWS and col >= 0 and col < COLS


## True when `a` and `b` are different cells orthogonally adjacent (Manhattan
## distance 1). Coordinates are Vector2i(x=col, y=row).
func adjacent(a: Vector2i, b: Vector2i) -> bool:
	if a == b:
		return false
	return absi(a.x - b.x) + absi(a.y - b.y) == 1


## Scans the board for horizontal and vertical runs of MIN_MATCH+ same gems.
## Returns runs in deterministic order: row-by-row horizontals first, then
## col-by-col verticals. Each run is a Dictionary:
##   {"type": int, "cells": Array[Vector2i] (x=col, y=row, in line order),
##    "len": int, "triggers": int, "dir": Vector2i(dc, dr)}
## Crossing horizontal and vertical matches are reported as separate runs.
## Trigger scoring: 3 => 1, 4 => 2, 5+ => 3 (clampi(len - 2, 1, 3)).
func find_matches() -> Array:
	var runs: Array = []
	for r in ROWS:
		_append_horizontal_runs(runs, r)
	for c in COLS:
		_append_vertical_runs(runs, c)
	return runs


func _append_horizontal_runs(runs: Array, r: int) -> void:
	var c := 0
	while c < COLS:
		var t: int = grid[r][c]
		if t == EMPTY:
			c += 1
			continue
		var end := c + 1
		while end < COLS and grid[r][end] == t:
			end += 1
		var length := end - c
		if length >= MIN_MATCH:
			var cells: Array[Vector2i] = []
			for cc in range(c, end):
				cells.append(Vector2i(cc, r))
			runs.append({
				"type": t,
				"cells": cells,
				"len": length,
				"triggers": clampi(length - 2, 1, 3),
				"dir": Vector2i(1, 0),
			})
		c = end


func _append_vertical_runs(runs: Array, c: int) -> void:
	var r := 0
	while r < ROWS:
		var t: int = grid[r][c]
		if t == EMPTY:
			r += 1
			continue
		var end := r + 1
		while end < ROWS and grid[end][c] == t:
			end += 1
		var length := end - r
		if length >= MIN_MATCH:
			var cells: Array[Vector2i] = []
			for rr in range(r, end):
				cells.append(Vector2i(c, rr))
			runs.append({
				"type": t,
				"cells": cells,
				"len": length,
				"triggers": clampi(length - 2, 1, 3),
				"dir": Vector2i(0, 1),
			})
		r = end


## Unique cells across all runs, preserving first-seen order.
func unique_match_cells(runs: Array) -> Array[Vector2i]:
	var seen := {}
	var out: Array[Vector2i] = []
	for run in runs:
		var cells: Array = run["cells"]
		for cell in cells:
			var p: Vector2i = cell
			if not seen.has(p):
				seen[p] = true
				out.append(p)
	return out


## Swaps the values of any two in-bounds cells. Returns false if either cell is
## out of bounds. Gameplay restricts swaps to adjacent cells with
## is_valid_swap(); this primitive does not.
func swap_cells(a: Vector2i, b: Vector2i) -> bool:
	if not in_bounds(a.y, a.x) or not in_bounds(b.y, b.x):
		return false
	if a == b:
		return true
	var tmp: int = grid[a.y][a.x]
	grid[a.y][a.x] = grid[b.y][b.x]
	grid[b.y][b.x] = tmp
	return true


## True iff `a` and `b` are in bounds, orthogonally adjacent, different gem
## types, and swapping them creates at least one match at either swapped cell.
## Restores the grid before returning. Intended for stable boards.
func is_valid_swap(a: Vector2i, b: Vector2i) -> bool:
	if not in_bounds(a.y, a.x) or not in_bounds(b.y, b.x):
		return false
	if not adjacent(a, b):
		return false
	return _valid_neighbor(a.y, a.x, b.y, b.x)


## Assumes (r1, c1) and (r2, c2) are in bounds and orthogonally adjacent.
## Temporarily swaps them and reports whether the swap creates a match at
## either swapped cell, restoring the grid before returning.
func _valid_neighbor(r1: int, c1: int, r2: int, c2: int) -> bool:
	var t1: int = grid[r1][c1]
	var t2: int = grid[r2][c2]
	if t1 == EMPTY or t2 == EMPTY or t1 == t2:
		return false
	grid[r1][c1] = t2
	grid[r2][c2] = t1
	var matched := _has_match_at(r1, c1) or _has_match_at(r2, c2)
	grid[r1][c1] = t1
	grid[r2][c2] = t2
	return matched


## True when the gem at (r, c) belongs to a horizontal or vertical run of 3+.
func _has_match_at(row: int, col: int) -> bool:
	var t: int = grid[row][col]
	if t == EMPTY:
		return false
	var count := 1
	var c := col - 1
	while c >= 0 and grid[row][c] == t:
		count += 1
		if count >= MIN_MATCH:
			return true
		c -= 1
	c = col + 1
	while c < COLS and grid[row][c] == t:
		count += 1
		if count >= MIN_MATCH:
			return true
		c += 1
	count = 1
	var r := row - 1
	while r >= 0 and grid[r][col] == t:
		count += 1
		if count >= MIN_MATCH:
			return true
		r -= 1
	r = row + 1
	while r < ROWS and grid[r][col] == t:
		count += 1
		if count >= MIN_MATCH:
			return true
		r += 1
	return false


## All valid adjacent swaps on a stable board as [a, b] pairs of Vector2i.
## Canonical and duplicate-free: iterates cells row-major and checks the right
## neighbor then the down neighbor, with earlier cells first in each pair.
func valid_swaps() -> Array:
	var out: Array = []
	for r in ROWS:
		for c in COLS:
			if c + 1 < COLS and _valid_neighbor(r, c, r, c + 1):
				out.append([Vector2i(c, r), Vector2i(c + 1, r)])
			if r + 1 < ROWS and _valid_neighbor(r, c, r + 1, c):
				out.append([Vector2i(c, r), Vector2i(c, r + 1)])
	return out


## Fast short-circuit check for whether any valid swap exists.
func has_valid_move() -> bool:
	for r in ROWS:
		for c in COLS:
			if c + 1 < COLS and _valid_neighbor(r, c, r, c + 1):
				return true
			if r + 1 < ROWS and _valid_neighbor(r, c, r + 1, c):
				return true
	return false


## Sets the listed cells to EMPTY. Out-of-bounds entries are ignored.
func remove_cells(cells: Array) -> void:
	for cell in cells:
		var p: Vector2i = cell
		if in_bounds(p.y, p.x):
			grid[p.y][p.x] = EMPTY


## Compacts non-empty gems downward within each column. Returns true if any
## gem moved.
func apply_gravity() -> bool:
	var moved := false
	for c in COLS:
		var write := ROWS - 1
		for r in range(ROWS - 1, -1, -1):
			var v: int = grid[r][c]
			if v != EMPTY:
				if write != r:
					grid[write][c] = v
					grid[r][c] = EMPTY
					moved = true
				write -= 1
	return moved


## Fills every EMPTY cell with a random gem type (1..GEM_TYPES) from rng.
## Returns the number of cells filled. Does not suppress matches (cascades are
## intentional).
func fill_empty() -> int:
	var filled := 0
	for r in ROWS:
		for c in COLS:
			if grid[r][c] == EMPTY:
				grid[r][c] = rng.randi_range(1, GEM_TYPES)
				filled += 1
	return filled


## Repeatedly: find matches -> tally triggers/runs/cleared -> remove unique
## cells -> apply gravity -> fill empties, until the board is stable. Bounded
## by MAX_CASCADE_STEPS. Mutates the board.
## Returns {"triggers": int, "runs": int, "steps": int, "cleared": int}, where
## `steps` is the number of cascade waves resolved.
func resolve_all() -> Dictionary:
	var triggers := 0
	var runs_count := 0
	var steps := 0
	var cleared := 0
	var mask := PackedByteArray()
	mask.resize(ROWS * COLS)
	for _step in MAX_CASCADE_STEPS:
		mask.fill(0)
		var wave_runs := 0
		# Horizontal runs, row-major, marking cells for clearing.
		for row in ROWS:
			var hc := 0
			while hc < COLS:
				var ht: int = grid[row][hc]
				if ht == EMPTY:
					hc += 1
					continue
				var hend := hc + 1
				while hend < COLS and grid[row][hend] == ht:
					hend += 1
				var hlen := hend - hc
				if hlen >= MIN_MATCH:
					wave_runs += 1
					triggers += clampi(hlen - 2, 1, 3)
					var hbase := row * COLS
					for cc in range(hc, hend):
						mask[hbase + cc] = 1
				hc = hend
		# Vertical runs, column-major, sharing the same cell mask.
		for col in COLS:
			var vr := 0
			while vr < ROWS:
				var vt: int = grid[vr][col]
				if vt == EMPTY:
					vr += 1
					continue
				var vend := vr + 1
				while vend < ROWS and grid[vend][col] == vt:
					vend += 1
				var vlen := vend - vr
				if vlen >= MIN_MATCH:
					wave_runs += 1
					triggers += clampi(vlen - 2, 1, 3)
					for rr in range(vr, vend):
						mask[rr * COLS + col] = 1
				vr = vend
		if wave_runs == 0:
			break
		steps += 1
		runs_count += wave_runs
		var wave_cleared := 0
		for row in ROWS:
			var base := row * COLS
			for col in COLS:
				if mask[base + col] != 0:
					wave_cleared += 1
		cleared += wave_cleared
		_compact_masked(mask)
		fill_empty()
	return {"triggers": triggers, "runs": runs_count, "steps": steps, "cleared": cleared}


## Marks horizontal runs in `row` into `mask` and returns their triggers.
func _mark_row_runs(mask: PackedByteArray, row: int) -> int:
	var total := 0
	var hc := 0
	while hc < COLS:
		var ht: int = grid[row][hc]
		if ht == EMPTY:
			hc += 1
			continue
		var hend := hc + 1
		while hend < COLS and grid[row][hend] == ht:
			hend += 1
		var hlen := hend - hc
		if hlen >= MIN_MATCH:
			total += clampi(hlen - 2, 1, 3)
			var base := row * COLS
			for cc in range(hc, hend):
				mask[base + cc] = 1
		hc = hend
	return total


## Marks vertical runs in `col` into `mask` and returns their triggers.
func _mark_col_runs(mask: PackedByteArray, col: int) -> int:
	var total := 0
	var vr := 0
	while vr < ROWS:
		var vt: int = grid[vr][col]
		if vt == EMPTY:
			vr += 1
			continue
		var vend := vr + 1
		while vend < ROWS and grid[vend][col] == vt:
			vend += 1
		var vlen := vend - vr
		if vlen >= MIN_MATCH:
			total += clampi(vlen - 2, 1, 3)
			for rr in range(vr, vend):
				mask[rr * COLS + col] = 1
		vr = vend
	return total


## Removes masked cells and compacts each column downward in one pass,
## clearing the vacated cells at the top of each column to EMPTY. Equivalent to
## remove_cells(masked cells) + apply_gravity(), preserving gem order.
func _compact_masked(mask: PackedByteArray) -> void:
	for col in COLS:
		var write := ROWS - 1
		for r in range(ROWS - 1, -1, -1):
			if mask[r * COLS + col] != 0:
				continue
			var v: int = grid[r][col]
			if v != EMPTY:
				grid[write][col] = v
				write -= 1
		for r in range(write, -1, -1):
			grid[r][col] = EMPTY


## Fast internal path used by AI lookahead. Assumes a previously stable board
## has just had its (a, b) values swapped, resolves all resulting matches and
## cascades, and returns total triggers. The resulting board and rng state are
## identical to swap_cells(a, b) + resolve_all(), but the first wave scans only
## lines touching the swapped cells (an untouched line cannot gain a match).
func resolve_swap_triggers(a: Vector2i, b: Vector2i) -> int:
	var triggers := 0
	var mask := PackedByteArray()
	mask.resize(ROWS * COLS)
	mask.fill(0)
	var row_lo := mini(a.y, b.y)
	var row_hi := maxi(a.y, b.y)
	var col_lo := mini(a.x, b.x)
	var col_hi := maxi(a.x, b.x)
	for row in range(row_lo, row_hi + 1):
		triggers += _mark_row_runs(mask, row)
	for col in range(col_lo, col_hi + 1):
		triggers += _mark_col_runs(mask, col)
	if triggers <= 0:
		return 0
	_compact_masked(mask)
	fill_empty()
	for _step in MAX_CASCADE_STEPS:
		mask.fill(0)
		var wave_triggers := 0
		for row in ROWS:
			wave_triggers += _mark_row_runs(mask, row)
		for col in COLS:
			wave_triggers += _mark_col_runs(mask, col)
		if wave_triggers <= 0:
			break
		triggers += wave_triggers
		_compact_masked(mask)
		fill_empty()
	return triggers


## Applies a full move for whichever side is active. If (a, b) is not a valid
## swap, the board is left untouched and the result has valid=false and zero
## tallies. Otherwise swaps, resolves all cascades, and returns the resolve
## tally plus "valid": true (keys: valid, triggers, runs, steps, cleared).
func apply_move(a: Vector2i, b: Vector2i) -> Dictionary:
	if not is_valid_swap(a, b):
		return {"valid": false, "triggers": 0, "runs": 0, "steps": 0, "cleared": 0}
	swap_cells(a, b)
	var result := resolve_all()
	result["valid"] = true
	return result


## ASCII rendering of the board for debugging/tests: 8 lines, "." for empty
## and "1".."6" for gem types.
func to_ascii() -> String:
	var lines: Array[String] = []
	for r in ROWS:
		var s := ""
		for c in COLS:
			var v: int = grid[r][c]
			s += "." if v == EMPTY else str(v)
		lines.append(s)
	return "\n".join(lines)
