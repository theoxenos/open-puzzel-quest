extends SceneTree
## Headless rules and AI checks for the match-3 BoardLogic and BattleAI.
## Run: godot --headless --path . --script tools/test_logic.gd
## Prints one ok/FAIL line per check and a final RESULT line; exits nonzero on
## any failure. Boards are crafted from a stable Latin-square base where
## possible so tests do not depend on fragile random layouts.

var failures := 0


func check(cond: bool, msg: String) -> void:
	if cond:
		print("  ok  ", msg)
	else:
		failures += 1
		print("  FAIL ", msg)


func _initialize() -> void:
	_test_board_basics()
	_test_matches()
	_test_swaps()
	_test_resolution_primitives()
	_test_resolve_and_apply_move()
	_test_clone_and_reset()
	_test_ai()
	print("RESULT failures=%d" % failures)
	quit(1 if failures > 0 else 0)


# --- Helpers ----------------------------------------------------------------

func _blank_board() -> BoardLogic:
	var b := BoardLogic.new()
	_clear(b)
	return b


func _clear(b: BoardLogic) -> void:
	for r in BoardLogic.ROWS:
		for c in BoardLogic.COLS:
			b.grid[r][c] = BoardLogic.EMPTY


## Stable 6-color Latin square: no matches and no valid swaps.
func _latin(b: BoardLogic) -> void:
	for r in BoardLogic.ROWS:
		for c in BoardLogic.COLS:
			b.grid[r][c] = ((r + c) % BoardLogic.GEM_TYPES) + 1


## Places [row, col, type] entries directly into the grid.
func _put(b: BoardLogic, placements: Array) -> void:
	for p in placements:
		b.grid[int(p[0])][int(p[1])] = int(p[2])


func _build(b: BoardLogic, placements: Array) -> void:
	_put(b, placements)


func _full(b: BoardLogic) -> bool:
	if b.grid.size() != BoardLogic.ROWS:
		return false
	for r in BoardLogic.ROWS:
		var row: Array = b.grid[r]
		if row.size() != BoardLogic.COLS:
			return false
		for c in BoardLogic.COLS:
			var v := int(row[c])
			if v < 1 or v > BoardLogic.GEM_TYPES:
				return false
	return true


func _planted_board() -> BoardLogic:
	# Stable Latin base plus one planted swap: swapping (2,6) with (2,7)
	# turns row 7 columns 0..2 into 3 3 3.
	var b := BoardLogic.new()
	_latin(b)
	_build(b, [[7, 0, 3], [7, 1, 3], [7, 2, 1], [6, 2, 3]])
	return b


func _cascade_board() -> BoardLogic:
	# Latin base with separators at column 0 rows 1 and 3, each part of a
	# horizontal 3-match (wave 1). Three 2s at column 0 rows 0, 2 and 4 fall
	# together after wave 1 and form a vertical 3-match (wave 2).
	var b := BoardLogic.new()
	_latin(b)
	_build(b, [
		[0, 0, 2], [2, 0, 2], [4, 0, 2],
		[1, 0, 4], [1, 1, 4], [1, 2, 4],
		[3, 0, 5], [3, 1, 5], [3, 2, 5],
	])
	return b


# --- Tests ------------------------------------------------------------------

func _test_board_basics() -> void:
	print("== Board basics / reset ==")
	check(
		BoardLogic.COLS == 8 and BoardLogic.ROWS == 8
		and BoardLogic.EMPTY == 0 and BoardLogic.PLAYER == 1
		and BoardLogic.ENEMY == 2 and BoardLogic.GEM_TYPES == 6
		and BoardLogic.MIN_MATCH == 3,
		"constants: 8x8, EMPTY=0, PLAYER=1, ENEMY=2, 6 gems, min match 3"
	)
	var b := BoardLogic.new(12345)
	check(_full(b), "seeded board is a full 8x8 grid of gem types 1..6")
	check(b.find_matches().is_empty(), "seeded board has no initial matches")
	check(b.has_valid_move() and not b.valid_swaps().is_empty(), "seeded board has at least one valid move")

	var gen_ok := true
	var det_ok := true
	var seen := {}
	for seed in range(1, 61):
		var a := BoardLogic.new(seed)
		var a2 := BoardLogic.new(seed)
		if not _full(a) or not a.find_matches().is_empty() or not a.has_valid_move():
			gen_ok = false
		if a.to_ascii() != a2.to_ascii() or a.rng.seed != a2.rng.seed or a.rng.state != a2.rng.state:
			det_ok = false
		seen[a.to_ascii()] = true
	check(gen_ok, "60 different seeds generate full, match-free, playable boards")
	check(det_ok, "same seed reproduces identical board and rng state")
	check(seen.size() >= 50, "different seeds vary boards (%d/60 unique)" % seen.size())

	var r1 := BoardLogic.new()
	var r2 := BoardLogic.new()
	check(
		_full(r1) and _full(r2) and r1.find_matches().is_empty() and r2.find_matches().is_empty()
		and r1.has_valid_move() and r2.has_valid_move(),
		"unseeded boards (p_seed=0) are valid too"
	)

	var ab := _blank_board()
	_build(ab, [[0, 0, 1], [0, 7, 6], [7, 3, 5]])
	var alines := ab.to_ascii().split("\n")
	check(alines.size() == 8, "to_ascii returns 8 lines")
	check(
		alines.size() == 8 and alines[0] == "1......6" and alines[1] == "........"
		and alines[7] == "...5....",
		"to_ascii uses '.' for empty and digits for gem types"
	)
	var glines := BoardLogic.new(5).to_ascii().split("\n")
	var ascii_ok := glines.size() == 8
	for line in glines:
		if line.length() != 8:
			ascii_ok = false
		for i in line.length():
			if not ".123456".contains(line[i]):
				ascii_ok = false
	check(ascii_ok, "generated to_ascii is 8 lines x 8 characters of '.'/'1'..'6'")

	check(
		ab.in_bounds(0, 0) and ab.in_bounds(7, 7) and not ab.in_bounds(-1, 0)
		and not ab.in_bounds(0, -1) and not ab.in_bounds(8, 0) and not ab.in_bounds(0, 8),
		"in_bounds accepts 0..7 and rejects outside cells"
	)
	check(
		ab.adjacent(Vector2i(2, 2), Vector2i(3, 2))
		and ab.adjacent(Vector2i(2, 2), Vector2i(2, 3))
		and not ab.adjacent(Vector2i(2, 2), Vector2i(2, 2))
		and not ab.adjacent(Vector2i(2, 2), Vector2i(3, 3))
		and not ab.adjacent(Vector2i(2, 2), Vector2i(4, 2)),
		"adjacent is orthogonal-only and excludes the same cell"
	)


func _test_matches() -> void:
	print("== Matches ==")
	var b := _blank_board()
	_build(b, [[7, 0, 3], [7, 1, 3], [7, 2, 3]])
	var runs := b.find_matches()
	check(
		runs.size() == 1 and int(runs[0]["type"]) == 3 and int(runs[0]["len"]) == 3
		and int(runs[0]["triggers"]) == 1 and runs[0]["dir"] == Vector2i(1, 0),
		"horizontal 3-run reports type, len=3, triggers=1, dir=(dc,dr)"
	)
	check(
		runs.size() == 1 and runs[0]["cells"] == [Vector2i(0, 7), Vector2i(1, 7), Vector2i(2, 7)],
		"horizontal cells are Vector2i(x=col, y=row) in line order"
	)

	var length_ok := true
	for length in [3, 4, 5, 6]:
		var lb := _blank_board()
		var placements: Array = []
		for c in length:
			placements.append([7, c, 2])
		_put(lb, placements)
		var lruns := lb.find_matches()
		var expected := 1 if length == 3 else (2 if length == 4 else 3)
		if lruns.size() != 1 or int(lruns[0]["len"]) != length or int(lruns[0]["triggers"]) != expected or lruns[0]["cells"].size() != length:
			length_ok = false
	check(length_ok, "trigger scoring: 3 -> 1, 4 -> 2, 5+/6 -> 3")

	var vb := _blank_board()
	_build(vb, [[5, 4, 2], [6, 4, 2], [7, 4, 2]])
	runs = vb.find_matches()
	check(
		runs.size() == 1 and int(runs[0]["type"]) == 2 and int(runs[0]["len"]) == 3
		and int(runs[0]["triggers"]) == 1 and runs[0]["dir"] == Vector2i(0, 1)
		and runs[0]["cells"] == [Vector2i(4, 5), Vector2i(4, 6), Vector2i(4, 7)],
		"vertical 3-run reports dir=(0,1) and top-to-bottom cells"
	)

	var db := _blank_board()
	_build(db, [[0, 0, 1], [1, 1, 1], [2, 2, 1], [3, 3, 1]])
	var adb := _blank_board()
	_build(adb, [[2, 0, 2], [3, 1, 2], [4, 2, 2], [5, 3, 2]])
	check(db.find_matches().is_empty(), "down-right diagonal of 4 is not a match")
	check(adb.find_matches().is_empty(), "up-right diagonal of 4 is not a match")

	var tb := _blank_board()
	_build(tb, [
		[7, 0, 4], [7, 1, 4], [7, 2, 4],
		[5, 1, 4], [6, 1, 4],
	])
	runs = tb.find_matches()
	check(runs.size() == 2, "crossing T shape yields two separate runs")
	check(
		runs.size() == 2 and runs[0]["dir"] == Vector2i(1, 0) and int(runs[0]["len"]) == 3
		and runs[1]["dir"] == Vector2i(0, 1) and int(runs[1]["len"]) == 3,
		"crossing runs: horizontal first, then vertical"
	)
	var ucells := tb.unique_match_cells(runs)
	check(
		ucells.size() == 5 and ucells.has(Vector2i(1, 7)) and ucells.has(Vector2i(0, 7))
		and ucells.has(Vector2i(1, 5)) and ucells.has(Vector2i(1, 6)),
		"unique_match_cells deduplicates the shared crossing cell (5 cells)"
	)
	var total_triggers := 0
	for run in runs:
		total_triggers += int(run["triggers"])
	check(total_triggers == 2, "crossing runs each score 1 trigger")

	var ob := _blank_board()
	_build(ob, [
		[5, 0, 1], [5, 1, 1], [5, 2, 1],
		[2, 3, 2], [2, 4, 2], [2, 5, 2],
		[0, 7, 3], [1, 7, 3], [2, 7, 3],
		[4, 6, 4], [5, 6, 4], [6, 6, 4],
	])
	runs = ob.find_matches()
	var order_ok := runs.size() == 4
	if order_ok:
		order_ok = (
			int(runs[0]["type"]) == 2 and runs[0]["dir"] == Vector2i(1, 0)
			and int(runs[1]["type"]) == 1 and runs[1]["dir"] == Vector2i(1, 0)
			and int(runs[2]["type"]) == 4 and runs[2]["dir"] == Vector2i(0, 1)
			and int(runs[3]["type"]) == 3 and runs[3]["dir"] == Vector2i(0, 1)
		)
	check(order_ok, "run order is row-major horizontals then column-major verticals")


func _test_swaps() -> void:
	print("== Swaps ==")
	var latin := BoardLogic.new()
	_latin(latin)
	check(latin.find_matches().is_empty(), "Latin base board has no matches")
	check(latin.valid_swaps().is_empty() and not latin.has_valid_move(), "Latin base board has no valid swaps")

	var lb := _planted_board()
	var pswaps := lb.valid_swaps()
	check(pswaps.size() == 1, "planted board has exactly one valid swap (got %d)" % pswaps.size())
	check(
		pswaps.size() == 1 and pswaps[0][0] == Vector2i(2, 6) and pswaps[0][1] == Vector2i(2, 7),
		"valid_swaps reports planted swap [(2,6),(2,7)] with earlier cell first"
	)
	check(lb.has_valid_move(), "has_valid_move agrees with non-empty valid_swaps")
	var pa := lb.to_ascii()
	var pstate := lb.rng.state
	check(
		lb.is_valid_swap(Vector2i(2, 6), Vector2i(2, 7)) and lb.is_valid_swap(Vector2i(2, 7), Vector2i(2, 6)),
		"is_valid_swap is symmetric for a valid adjacent match swap"
	)
	check(lb.to_ascii() == pa and lb.rng.state == pstate, "is_valid_swap restores the grid and leaves rng untouched")

	check(
		not latin.is_valid_swap(Vector2i(0, 0), Vector2i(1, 0)),
		"adjacent swap that creates no match is invalid"
	)
	check(
		not latin.is_valid_swap(Vector2i(0, 0), Vector2i(1, 1))
		and not latin.is_valid_swap(Vector2i(0, 0), Vector2i(2, 0))
		and not latin.is_valid_swap(Vector2i(0, 0), Vector2i(0, 0)),
		"diagonal, non-adjacent and same-cell swaps are invalid"
	)
	check(
		not latin.is_valid_swap(Vector2i(-1, 0), Vector2i(0, 0))
		and not latin.is_valid_swap(Vector2i(0, 0), Vector2i(8, 0)),
		"out-of-bounds swaps are invalid"
	)

	var same := _blank_board()
	_build(same, [[7, 0, 2], [7, 1, 2], [7, 2, 3]])
	check(not same.is_valid_swap(Vector2i(0, 7), Vector2i(1, 7)), "swapping identical gem types is invalid")
	# On the planted board this adjacent pair does not create a match.
	check(not lb.is_valid_swap(Vector2i(0, 7), Vector2i(1, 7)), "planted non-matching adjacent pair is invalid")

	var lv := BoardLogic.new()
	_latin(lv)
	var lva := lv.to_ascii()
	check(not lv.swap_cells(Vector2i(0, 0), Vector2i(8, 0)) and lv.to_ascii() == lva, "swap_cells rejects out-of-bounds swaps")
	var t0: int = lv.grid[0][0]
	var t1: int = lv.grid[3][5]
	check(
		lv.swap_cells(Vector2i(0, 0), Vector2i(5, 3)) and lv.grid[0][0] == t1 and lv.grid[3][5] == t0,
		"swap_cells swaps any two in-bounds cells, even non-adjacent"
	)
	check(lv.swap_cells(Vector2i(0, 0), Vector2i(5, 3)) and lv.to_ascii() == lva, "swap_cells can swap back")

	var all_ok := true
	var unique_ok := true
	for seed in range(1, 16):
		var sb := BoardLogic.new(seed)
		var vs := sb.valid_swaps()
		var keys := {}
		for sw in vs:
			if sw.size() != 2:
				all_ok = false
				continue
			var a: Vector2i = sw[0]
			var b: Vector2i = sw[1]
			if not sb.is_valid_swap(a, b):
				all_ok = false
			if not (a.y < b.y or (a.y == b.y and a.x < b.x)):
				all_ok = false
			var key := "%d-%d" % [a.y * BoardLogic.COLS + a.x, b.y * BoardLogic.COLS + b.x]
			if keys.has(key):
				unique_ok = false
			keys[key] = true
		if sb.has_valid_move() != (vs.size() > 0):
			all_ok = false
		var brute := 0
		for r in BoardLogic.ROWS:
			for c in BoardLogic.COLS:
				if c + 1 < BoardLogic.COLS and sb.is_valid_swap(Vector2i(c, r), Vector2i(c + 1, r)):
					brute += 1
				if r + 1 < BoardLogic.ROWS and sb.is_valid_swap(Vector2i(c, r), Vector2i(c, r + 1)):
					brute += 1
		if brute != vs.size():
			all_ok = false
	check(all_ok, "valid_swaps lists every valid adjacent swap (brute-force checked, 15 seeds)")
	check(unique_ok, "valid_swaps is canonical and duplicate-free across 15 seeds")


func _test_resolution_primitives() -> void:
	print("== Resolution primitives ==")
	var gb := _blank_board()
	_build(gb, [[0, 2, 1], [1, 2, 2], [4, 2, 3], [7, 2, 4]])
	check(gb.apply_gravity(), "apply_gravity reports movement when gems fall")
	check(
		gb.grid[4][2] == 1 and gb.grid[5][2] == 2 and gb.grid[6][2] == 3 and gb.grid[7][2] == 4,
		"gravity compacts gems to the bottom preserving vertical order"
	)
	check(
		gb.grid[0][2] == BoardLogic.EMPTY and gb.grid[1][2] == BoardLogic.EMPTY
		and gb.grid[2][2] == BoardLogic.EMPTY and gb.grid[3][2] == BoardLogic.EMPTY,
		"gravity leaves vacated cells EMPTY above the column"
	)
	check(not gb.apply_gravity(), "apply_gravity reports no movement on a settled board")

	var empties_before := 0
	for r in BoardLogic.ROWS:
		for c in BoardLogic.COLS:
			if gb.grid[r][c] == BoardLogic.EMPTY:
				empties_before += 1
	var st_before := gb.rng.state
	var filled := gb.fill_empty()
	check(filled == empties_before and filled == 60, "fill_empty returns number of empty cells filled (%d)" % filled)
	check(_full(gb), "fill_empty fills board with gem types 1..6")
	check(gb.rng.state != st_before, "fill_empty consumes rng")
	check(gb.fill_empty() == 0 and _full(gb), "fill_empty on a full board fills nothing")

	var rb := _blank_board()
	_build(rb, [[0, 0, 1], [1, 1, 2]])
	rb.remove_cells([Vector2i(0, 0), Vector2i(99, 99)])
	check(
		rb.grid[0][0] == BoardLogic.EMPTY and rb.grid[1][1] == 2,
		"remove_cells clears listed cells and ignores out-of-bounds entries"
	)


func _test_resolve_and_apply_move() -> void:
	print("== resolve_all / apply_move ==")
	var stable := BoardLogic.new(3)
	var sta := stable.to_ascii()
	var sts := stable.rng.state
	var zres := stable.resolve_all()
	check(
		int(zres["triggers"]) == 0 and int(zres["runs"]) == 0
		and int(zres["steps"]) == 0 and int(zres["cleared"]) == 0,
		"resolve_all on stable board returns zero tallies"
	)
	check(stable.to_ascii() == sta and stable.rng.state == sts, "resolve_all on stable board changes nothing")

	var cas := _cascade_board()
	check(cas.find_matches().size() == 2, "cascade board starts with two wave-1 matches")
	cas.rng.seed = 1
	var cres := cas.resolve_all()
	check(int(cres["steps"]) == 2, "resolve_all resolves a two-wave cascade (steps=%d)" % int(cres["steps"]))
	check(
		int(cres["runs"]) == 3 and int(cres["triggers"]) == 3,
		"cascade tallies runs=3, triggers=3 (got %s)" % str(cres)
	)
	check(int(cres["cleared"]) == 9, "cascade cleared=9 unique cells (got %d)" % int(cres["cleared"]))
	check(_full(cas) and cas.find_matches().is_empty(), "cascade leaves a full stable board")
	check(cas.has_valid_move(), "cascade leaves a playable board")

	var inv := BoardLogic.new()
	_latin(inv)
	inv.rng.seed = 5
	var ia := inv.to_ascii()
	var ist := inv.rng.state
	var ires := inv.apply_move(Vector2i(0, 0), Vector2i(1, 1))
	check(
		not bool(ires["valid"]) and int(ires["triggers"]) == 0 and int(ires["runs"]) == 0
		and int(ires["steps"]) == 0 and int(ires["cleared"]) == 0,
		"apply_move rejects diagonal/non-adjacent swap with zero tallies"
	)
	check(inv.to_ascii() == ia and inv.rng.state == ist, "invalid apply_move leaves board and rng unchanged")
	ires = inv.apply_move(Vector2i(0, 0), Vector2i(1, 0))
	check(
		not bool(ires["valid"]) and inv.to_ascii() == ia and inv.rng.state == ist,
		"apply_move rejects adjacent no-match swap without mutating"
	)
	ires = inv.apply_move(Vector2i(0, 0), Vector2i(8, 0))
	check(
		not bool(ires["valid"]) and inv.to_ascii() == ia and inv.rng.state == ist,
		"apply_move rejects out-of-bounds swap without mutating"
	)

	var pm := _planted_board()
	pm.rng.seed = 1
	var pa := pm.to_ascii()
	var pst := pm.rng.state
	var pres := pm.apply_move(Vector2i(2, 6), Vector2i(2, 7))
	check(
		bool(pres["valid"]) and int(pres["triggers"]) == 1 and int(pres["runs"]) == 1
		and int(pres["steps"]) == 1 and int(pres["cleared"]) == 3,
		"valid apply_move reports exact planted tally (got %s)" % str(pres)
	)
	check(_full(pm) and pm.find_matches().is_empty() and pm.has_valid_move(), "valid apply_move leaves full stable playable board")
	check(pm.to_ascii() != pa and pm.rng.state != pst, "valid apply_move changes board and advances rng")

	var gen_ok := true
	for seed in range(1, 16):
		var s := BoardLogic.new(seed)
		var vs := s.valid_swaps()
		var sw: Array = vs[seed % vs.size()]
		var r := s.apply_move(sw[0], sw[1])
		if (
			not bool(r["valid"]) or int(r["triggers"]) < 1 or int(r["runs"]) < 1
			or int(r["steps"]) < 1 or int(r["cleared"]) < 3
		):
			gen_ok = false
		if not _full(s) or not s.find_matches().is_empty() or not s.has_valid_move():
			gen_ok = false
	check(gen_ok, "valid apply_move preserves tally and board invariants across 15 seeds")


func _test_clone_and_reset() -> void:
	print("== clone / reset ==")
	var orig := BoardLogic.new(2024)
	var orig_ascii := orig.to_ascii()
	var orig_seed := orig.rng.seed
	var orig_state := orig.rng.state
	var cl1 := orig.clone()
	var cl2 := orig.clone()
	check(cl1.to_ascii() == orig_ascii and cl2.to_ascii() == orig_ascii, "clone copies the grid")
	check(
		cl1.rng.seed == orig_seed and cl1.rng.state == orig_state
		and cl2.rng.seed == orig_seed and cl2.rng.state == orig_state,
		"clone copies rng seed and state"
	)
	var different := 1 if int(cl1.grid[0][0]) != 1 else 2
	cl1.grid[0][0] = different
	check(cl1.to_ascii() != orig_ascii and orig.to_ascii() == orig_ascii, "mutating a clone grid does not affect original")
	var _waste := cl1.rng.randf()
	check(orig.rng.state == orig_state, "advancing a clone rng does not affect original")

	var sw: Array = orig.valid_swaps()[0]
	var d1 := orig.clone()
	var d2 := orig.clone()
	var r1 := d1.apply_move(sw[0], sw[1])
	var r2 := d2.apply_move(sw[0], sw[1])
	check(
		d1.to_ascii() == d2.to_ascii() and d1.rng.state == d2.rng.state and r1 == r2,
		"clones applying the same move resolve deterministically"
	)
	check(orig.to_ascii() == orig_ascii and orig.rng.state == orig_state, "clone simulations leave original untouched")

	var rb := BoardLogic.new(77)
	var _waste2 := rb.rng.randf()
	rb.reset()
	check(_full(rb) and rb.find_matches().is_empty() and rb.has_valid_move(), "reset produces fresh full match-free playable board")
	var ra := BoardLogic.new(55)
	var rb2 := BoardLogic.new(55)
	ra.reset()
	rb2.reset()
	check(ra.to_ascii() == rb2.to_ascii() and ra.rng.state == rb2.rng.state, "reset is deterministic for equal rng states")


func _test_ai() -> void:
	print("== AI tests ==")
	var none := BoardLogic.new()
	_latin(none)
	none.rng.seed = 11
	var na := none.to_ascii()
	var ns := none.rng.state
	var nch := BattleAI.choose_swap(none, 1, null)
	check(nch.is_empty(), "AI returns [] when no valid swaps exist")
	check(none.to_ascii() == na and none.rng.state == ns, "AI no-move call leaves state unchanged")
	var nrng := RandomNumberGenerator.new()
	nrng.seed = 3
	var nch2 := BattleAI.choose_swap(none, 2, nrng)
	check(nch2.is_empty() and none.to_ascii() == na and none.rng.state == ns, "AI returns [] at depth 2 with rng and leaves state unchanged")

	var a1 := _planted_board()
	a1.rng.seed = 1
	var a1a := a1.to_ascii()
	var a1s := a1.rng.state
	var pick1 := BattleAI.choose_swap(a1)
	check(
		pick1.size() == 2 and pick1[0] == Vector2i(2, 6) and pick1[1] == Vector2i(2, 7),
		"default depth AI picks the only legal planted swap"
	)
	check(a1.to_ascii() == a1a and a1.rng.state == a1s, "AI default call does not mutate state")

	# Crafted board with three legal swaps and deterministic cascades at seed 76.
	var craft := BoardLogic.new()
	_latin(craft)
	_build(craft, [
		[7, 0, 3], [7, 1, 3], [7, 2, 1], [6, 2, 3],
		[7, 4, 3], [7, 5, 3], [7, 6, 1], [7, 7, 3], [6, 6, 3],
	])
	craft.rng.seed = 76
	var cws := craft.valid_swaps()
	check(cws.size() >= 2, "crafted AI board has multiple valid swaps (got %d)" % cws.size())
	var max_t := 0
	var min_t := 999999
	for sw in cws:
		var tmp := craft.clone()
		var rr := tmp.apply_move(sw[0], sw[1])
		max_t = maxi(max_t, int(rr["triggers"]))
		min_t = mini(min_t, int(rr["triggers"]))
	check(max_t > min_t, "crafted board has differing resolved triggers (max=%d min=%d)" % [max_t, min_t])
	check(
		BattleAI._best_immediate_triggers(craft) == max_t,
		"AI best-immediate helper matches resolved max (%d)" % max_t
	)
	var ca := craft.to_ascii()
	var cs := craft.rng.state
	var pick := BattleAI.choose_swap(craft, 1, null)
	var pick_ok := pick.size() == 2 and craft.is_valid_swap(pick[0], pick[1])
	var pick_t := 0
	if pick_ok:
		var pc := craft.clone()
		var pr := pc.apply_move(pick[0], pick[1])
		pick_t = int(pr["triggers"])
	check(pick_ok and pick_t == max_t, "depth 1 picks maximum immediate resolved triggers (%d == max %d)" % [pick_t, max_t])
	check(craft.to_ascii() == ca and craft.rng.state == cs, "AI depth 1 does not mutate grid or rng")

	var ev := BoardLogic.new(5)
	var ev_enemy := BattleAI._static_eval(ev, BoardLogic.ENEMY)
	var ev_player := BattleAI._static_eval(ev, BoardLogic.PLAYER)
	check(ev_enemy == -ev_player and ev_enemy > 0.0, "leaf static eval sign follows side to move")

	for depth in [1, 2]:
		var invariants_ok := true
		var max_dt := 0
		for seed in range(1, 6):
			var s := BoardLogic.new(seed)
			var sa := s.to_ascii()
			var ss := s.rng.state
			var sd := s.rng.seed
			var t0 := Time.get_ticks_msec()
			var ch := BattleAI.choose_swap(s, depth, null)
			var dt := Time.get_ticks_msec() - t0
			if dt > max_dt:
				max_dt = dt
			if ch.size() != 2:
				invariants_ok = false
				continue
			var a: Vector2i = ch[0]
			var b: Vector2i = ch[1]
			if not s.is_valid_swap(a, b) or not s.adjacent(a, b):
				invariants_ok = false
			var c := s.clone()
			var rr := c.apply_move(a, b)
			if not bool(rr["valid"]) or int(rr["triggers"]) < 1:
				invariants_ok = false
			if s.to_ascii() != sa or s.rng.state != ss or s.rng.seed != sd:
				invariants_ok = false
		check(invariants_ok, "AI depth %d returns a valid non-mutating swap across 5 seeds" % depth)
		if depth == 2:
			print("  info depth 2 max time over 5 seeds: %d ms" % max_dt)
			check(max_dt < 3000, "AI depth 2 responds under 3000 ms (%d ms)" % max_dt)

	var cl := BoardLogic.new(11)
	var d1_pick := BattleAI.choose_swap(cl, 1, null)
	var d0_pick := BattleAI.choose_swap(cl, 0, null)
	var d2_pick := BattleAI.choose_swap(cl, 2, null)
	var d9_pick := BattleAI.choose_swap(cl, 99, null)
	check(d0_pick == d1_pick and d9_pick == d2_pick, "AI depth is clamped to 1..2")
	check(
		d1_pick.size() == 2 and cl.is_valid_swap(d1_pick[0], d1_pick[1])
		and d2_pick.size() == 2 and cl.is_valid_swap(d2_pick[0], d2_pick[1]),
		"clamped AI choices are valid swaps"
	)

	var jrng := RandomNumberGenerator.new()
	jrng.seed = 999
	var js := BoardLogic.new(13)
	var ja := js.to_ascii()
	var jst := js.rng.state
	var jsd := js.rng.seed
	var jch := BattleAI.choose_swap(js, 1, jrng)
	check(jch.size() == 2 and js.is_valid_swap(jch[0], jch[1]), "AI accepts tie-break rng and returns a valid swap")
	check(js.to_ascii() == ja and js.rng.state == jst and js.rng.seed == jsd, "AI with rng leaves board/rng untouched")
