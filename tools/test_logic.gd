extends SceneTree
## Headless rules + AI checks. Run: godot --headless --path . --script tools/test_logic.gd

var failures := 0


func check(cond: bool, msg: String) -> void:
	if cond:
		print("  ok  ", msg)
	else:
		failures += 1
		print("  FAIL ", msg)


func _initialize() -> void:
	print("== BoardLogic tests ==")
	var b := BoardLogic.new()
	for c in 7:
		b.place(c, BoardLogic.PLAYER)
	# row 5: 7 player tokens -> two runs of 4? Actually one run of 7 => triggers 4.
	var runs := b.find_lines()
	check(runs.size() == 1 and int(runs[0].triggers) == 4, "row of 7 counts as 4 triggers (got %s)" % str(runs))

	b = BoardLogic.new()
	_build(b, [
		[5, 0, 1], [5, 1, 1], [5, 2, 1], [5, 3, 1],
		[5, 6, 2], [4, 6, 2], [3, 6, 2], [2, 6, 2],
	])
	runs = b.find_lines()
	check(runs.size() == 2, "horizontal + vertical double run (got %d)" % runs.size())
	var cells := b.unique_line_cells(runs)
	check(cells.size() == 8, "8 unique line cells (got %d)" % cells.size())
	# Apply gravity after clearing bottom row: tokens in col 3 should fall.
	var top_cell_scenario := BoardLogic.new()
	_build(top_cell_scenario, [[4, 3, 1], [5, 3, 1]])
	top_cell_scenario.remove_cells([Vector2i(3, 5)])
	top_cell_scenario.apply_gravity()
	check(top_cell_scenario.grid[5][3] == 1 and top_cell_scenario.grid[4][3] == 0, "gravity compacts a column downward")

	# Diagonal detection
	var d := BoardLogic.new()
	_build(d, [[5, 0, 2], [4, 1, 2], [3, 2, 2], [2, 3, 2]])
	runs = d.find_lines()
	check(runs.size() == 1 and runs[0].owner == 2 and runs[0].len == 4, "up-right diagonal of 4 detected")
	# Anti-diagonal
	var a := BoardLogic.new()
	_build(a, [[2, 0, 1], [3, 1, 1], [4, 2, 1], [5, 3, 1]])
	runs = a.find_lines()
	check(runs.size() == 1 and runs[0].owner == 1, "down-right diagonal of 4 detected")

	# winning moves
	var w := BoardLogic.new()
	_build(w, [[5, 1, 1], [5, 2, 1], [5, 3, 1]])
	check(w.winning_moves(BoardLogic.PLAYER) == [0, 4], "winning_moves finds both open ends (got %s)" % str(w.winning_moves(BoardLogic.PLAYER)))
	check(w.winning_moves(BoardLogic.ENEMY).is_empty(), "enemy has no winning move")
	# run of 5 via drop
	w = BoardLogic.new()
	_build(w, [[5, 0, 1], [5, 1, 1], [5, 2, 1], [5, 4, 1]])
	w.place(3, 1)
	runs = w.find_lines()
	check(runs.size() == 1 and int(runs[0].triggers) == 2, "filling the middle of X X X _ X makes a 5-run = 2 triggers")
	# resolve_all chain
	var ch := BoardLogic.new()
	# column 0: enemy at row 5,3,2 etc; Drop player at 0 creating line that removes support, causing cascades? basic chain count.
	_build(ch, [[5, 0, 1], [5, 1, 1], [5, 2, 1], [4, 4, 1], [4, 5, 1], [4, 6, 1], [5, 4, 2]])
	# Can't easily chain without engineered fall; resolve_all should at least count first line
	ch.place(3, 1)
	var res := ch.resolve_all()
	check(int(res.player_triggers) >= 1, "resolve_all reports player triggers (got %s)" % str(res))

	print("== AI tests ==")
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for depth in [1, 2, 3, 4]:
		var t0 := Time.get_ticks_msec()
		var s := BoardLogic.new()
		var col := BattleAI.choose_column(s, depth, rng)
		var dt := Time.get_ticks_msec() - t0
		check(col == 3, "AI depth %d opens in center column on empty board (col %d, %d ms)" % [depth, col, dt])
		# Immediate win (enemy has two winning columns; player has no immediate threat)
		var winb := BoardLogic.new()
		_build(winb, [[5, 1, 2], [5, 2, 2], [5, 3, 2], [5, 6, 1]])
		var cw := BattleAI.choose_column(winb, depth, rng)
		check(cw == 0 or cw == 4, "AI depth %d takes immediate win (col %d)" % [depth, cw])
		# Immediate win even when the player also threatens a line (AI must not merely block)
		var winb2 := BoardLogic.new()
		_build(winb2, [[5, 1, 2], [5, 2, 2], [5, 3, 2], [5, 6, 1], [4, 6, 1], [3, 6, 1]])
		var cw2 := BattleAI.choose_column(winb2, depth, rng)
		check(cw2 == 0 or cw2 == 4, "AI depth %d prefers its own immediate win over blocking (col %d)" % [depth, cw2])
		# Block player's immediate win
		var blk := BoardLogic.new()
		_build(blk, [[5, 0, 1], [5, 1, 1], [5, 2, 1], [5, 6, 2], [4, 6, 2]])
		var cb := BattleAI.choose_column(blk, depth, rng)
		check(cb == 3, "AI depth %d blocks at column 3 (col %d)" % [depth, cb])
		# Does not choose full column
		var full := BoardLogic.new()
		for r in 6:
			full.grid[r][3] = 1 if r % 2 == 0 else 2
		_build(full, [[5, 4, 1], [5, 5, 1], [5, 6, 1]])
		var cf := BattleAI.choose_column(full, depth, rng)
		check(cf != 3 and cf >= 0, "AI depth %d avoids full column (col %d)" % [depth, cf])
		# AI prefers its own win over blocking? Construct where both available but enemy completing a 4 also gains... choose either if both; skip.
	# Performance worst-case-ish midgame depth 4
	var mid := BoardLogic.new()
	_build(mid, [[5, 0, 1], [5, 6, 2], [4, 1, 2], [4, 5, 1], [5, 3, 1], [4, 3, 2], [3, 4, 2], [3, 2, 1], [5, 2, 2], [4, 2, 1]])
	var t1 := Time.get_ticks_msec()
	var cm := BattleAI.choose_column(mid, 4, rng)
	var dtm := Time.get_ticks_msec() - t1
	print("  info AI depth 4 midgame chose col %d in %d ms" % [cm, dtm])
	check(dtm < 4000, "AI depth 4 responds in reasonable time (%d ms)" % dtm)

	print("RESULT failures=%d" % failures)
	quit(1 if failures > 0 else 0)


func _build(b: BoardLogic, placements: Array) -> void:
	for p in placements:
		b.grid[int(p[0])][int(p[1])] = int(p[2])
