class_name BoardLogic
extends RefCounted
## Pure Connect-Four board rules: 7 columns x 6 rows, row 0 is the top row.
## Owners: 0 = empty, 1 = player (Ember), 2 = enemy (Hollow).
## A contiguous run of 4+ owned tokens is an "Oathline"; a run of length L
## counts as (L - 3) triggers. Lines shatter after resolving and tokens above fall.

const COLS := 7
const ROWS := 6
const EMPTY := 0
const PLAYER := 1
const ENEMY := 2
const DIRECTIONS := [[0, 1], [1, 0], [1, 1], [1, -1]]

var grid: Array = []


func _init() -> void:
	reset()


func reset() -> void:
	grid = []
	for r in ROWS:
		var row: Array[int] = []
		for c in COLS:
			row.append(EMPTY)
		grid.append(row)


func clone() -> BoardLogic:
	var b := BoardLogic.new()
	for r in ROWS:
		for c in COLS:
			b.grid[r][c] = grid[r][c]
	return b


func in_bounds(r: int, c: int) -> bool:
	return r >= 0 and r < ROWS and c >= 0 and c < COLS


func can_drop(col: int) -> bool:
	return col >= 0 and col < COLS and grid[0][col] == EMPTY


func landing_row(col: int) -> int:
	if col < 0 or col >= COLS:
		return -1
	for r in range(ROWS - 1, -1, -1):
		if grid[r][col] == EMPTY:
			return r
	return -1


func place(col: int, owner: int) -> int:
	var r := landing_row(col)
	if r >= 0:
		grid[r][col] = owner
	return r


func available_columns() -> Array[int]:
	var out: Array[int] = []
	for c in COLS:
		if can_drop(c):
			out.append(c)
	return out


func is_full() -> bool:
	for c in COLS:
		if can_drop(c):
			return false
	return true


func token_count() -> int:
	var n := 0
	for r in ROWS:
		for c in COLS:
			if grid[r][c] != EMPTY:
				n += 1
	return n


## Returns runs of 4+ same-owner tokens.
## Each run: {"owner": int, "cells": Array[Vector2i] (x=col, y=row), "len": int, "triggers": int, "dir": Vector2i}
func find_lines() -> Array:
	var runs: Array = []
	for d in DIRECTIONS:
		var dr: int = d[0]
		var dc: int = d[1]
		for r in ROWS:
			for c in COLS:
				var owner: int = grid[r][c]
				if owner == EMPTY:
					continue
				var pr := r - dr
				var pc := c - dc
				if in_bounds(pr, pc) and grid[pr][pc] == owner:
					continue
				var cells: Array[Vector2i] = []
				var rr := r
				var cc := c
				while in_bounds(rr, cc) and grid[rr][cc] == owner:
					cells.append(Vector2i(cc, rr))
					rr += dr
					cc += dc
				if cells.size() >= 4:
					runs.append({
						"owner": owner,
						"cells": cells,
						"len": cells.size(),
						"triggers": cells.size() - 3,
						"dir": Vector2i(dc, dr),
					})
	return runs


func unique_line_cells(runs: Array) -> Array[Vector2i]:
	var seen := {}
	var out: Array[Vector2i] = []
	for run in runs:
		for cell in run.cells:
			if not seen.has(cell):
				seen[cell] = true
				out.append(cell)
	return out


func remove_cells(cells: Array) -> void:
	for cell in cells:
		if in_bounds(cell.y, cell.x):
			grid[cell.y][cell.x] = EMPTY


## Compacts each column downward. Returns true if anything moved.
func apply_gravity() -> bool:
	var moved := false
	for c in COLS:
		var write := ROWS - 1
		for r in range(ROWS - 1, -1, -1):
			if grid[r][c] != EMPTY:
				if write != r:
					grid[write][c] = grid[r][c]
					grid[r][c] = EMPTY
					moved = true
				write -= 1
	return moved


## Does placing `owner` at (row, col) create a line of 4+?
func has_line_at(row: int, col: int, owner: int) -> bool:
	for d in DIRECTIONS:
		var dr: int = d[0]
		var dc: int = d[1]
		var count := 1
		var rr := row + dr
		var cc := col + dc
		while in_bounds(rr, cc) and grid[rr][cc] == owner:
			count += 1
			rr += dr
			cc += dc
		rr = row - dr
		cc = col - dc
		while in_bounds(rr, cc) and grid[rr][cc] == owner:
			count += 1
			rr -= dr
			cc -= dc
		if count >= 4:
			return true
	return false


## Columns where `owner` can drop right now and immediately form an Oathline.
func winning_moves(owner: int) -> Array[int]:
	var out: Array[int] = []
	var opp := ENEMY if owner == PLAYER else PLAYER
	for c in COLS:
		var r := landing_row(c)
		if r < 0:
			continue
		grid[r][c] = owner
		if has_line_at(r, c, owner):
			out.append(c)
		grid[r][c] = EMPTY
	return out


## Heuristic value of all 4-cell windows for `owner` (offense only).
func window_heuristic(owner: int) -> float:
	var opp := ENEMY if owner == PLAYER else PLAYER
	var total := 0.0
	for d in DIRECTIONS:
		var dr: int = d[0]
		var dc: int = d[1]
		for r in ROWS:
			for c in COLS:
				var er := r + dr * 3
				var ec := c + dc * 3
				if not in_bounds(er, ec):
					continue
				var mine := 0
				var theirs := 0
				var ok := true
				for i in 4:
					var v: int = grid[r + dr * i][c + dc * i]
					if v == owner:
						mine += 1
					elif v == opp:
						theirs += 1
						ok = false
						break
				if not ok:
					continue
				match mine:
					3: total += 14.0
					2: total += 2.6
					1: total += 0.35
	return total


## Clause: each owner token in central columns is worth a little.
func center_score(owner: int) -> float:
	var score := 0.0
	for c in COLS:
		var weight := 0.0
		match c:
			3: weight = 3.0
			2, 4: weight = 1.4
			1, 5: weight = 0.5
		for r in ROWS:
			if grid[r][c] == owner:
				score += weight
	return score


## Resolves every chain reaction on this board (mutates it).
## Returns {"player_triggers", "enemy_triggers", "runs", "steps"}.
func resolve_all() -> Dictionary:
	var result := {"player_triggers": 0, "enemy_triggers": 0, "runs": 0, "steps": 0}
	while true:
		var runs := find_lines()
		if runs.is_empty():
			break
		result.steps += 1
		var cells := unique_line_cells(runs)
		for run in runs:
			result.runs += 1
			if run.owner == PLAYER:
				result.player_triggers += int(run.triggers)
			else:
				result.enemy_triggers += int(run.triggers)
		remove_cells(cells)
		apply_gravity()
	return result


## Drops and resolves chains, returning trigger counts. Mutates the board.
func drop_and_resolve(col: int, owner: int) -> Dictionary:
	place(col, owner)
	return resolve_all()


## Static evaluation from `owner`'s perspective.
func evaluate(owner: int) -> float:
	var opp := ENEMY if owner == PLAYER else PLAYER
	var mine_win := winning_moves(owner).size()
	var theirs_win := winning_moves(opp).size()
	return (
		float(mine_win) * 26.0
		- float(theirs_win) * 34.0
		+ window_heuristic(owner)
		- 1.12 * window_heuristic(opp)
		+ center_score(owner)
		- 1.05 * center_score(opp)
	)


## ASCII representation useful for debugging and tests.
func to_ascii() -> String:
	var lines: Array[String] = []
	for r in ROWS:
		var s := ""
		for c in COLS:
			match int(grid[r][c]):
				1: s += "X"
				2: s += "O"
				_: s += "."
		lines.append(s)
	return "\n".join(lines)
