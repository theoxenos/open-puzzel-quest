class_name BattleAI
extends RefCounted
## Heuristic AI for the ENEMY side in the Bejeweled-style match-3 battle.
##
## Both sides legally may swap any adjacent pair that creates a match, so the
## side to move is the only thing that changes between turns. The AI evaluates
## swaps from the ENEMY's perspective:
##   - ENEMY triggers gained are positive, PLAYER triggers gained are negative,
##     each trigger worth TRIGGER_VALUE.
##   - At a leaf, the side to move is credited with 0.35 * TRIGGER_VALUE times
##     its best immediate one-move trigger count (positive for ENEMY to move,
##     negative for PLAYER to move).
##
## choose_swap() never mutates the supplied state (grid or rng). It clones for
## every simulation; clones carry an exact copy of the rng state so refills and
## cascades are deterministic. Depth 1 evaluates each legal swap directly;
## depth 2 adds the player's best minimizing reply via alpha-beta.

const TRIGGER_VALUE := 100.0
## Weight of the leaf "best immediate triggers for the side to move" term.
const LEAF_STATIC_WEIGHT := 0.35
## Tiny random tie-break (never overrides a trigger difference).
const TIE_BREAK_JITTER := 0.25
const INF := 1.0e12


## Chooses the ENEMY's swap from `state`. Returns [] when no valid swap exists,
## otherwise [a: Vector2i, b: Vector2i] where (a, b) is a valid adjacent swap.
## `depth` is clamped to 1..2. `rng`, when supplied, only breaks near-ties by
## at most +/- TIE_BREAK_JITTER. `state` is never modified.
static func choose_swap(state: BoardLogic, depth: int = 1, rng: RandomNumberGenerator = null) -> Array:
	if state == null:
		return []
	var swaps := state.valid_swaps()
	if swaps.is_empty():
		return []
	depth = clampi(depth, 1, 2)

	# Simulate every root swap once on a clone. Order candidates by immediate
	# trigger gain (best first) so alpha-beta prunes the player replies.
	var candidates: Array = []
	for sw in swaps:
		var a: Vector2i = sw[0]
		var b: Vector2i = sw[1]
		var child := state.clone()
		child.swap_cells(a, b)
		var triggers := child.resolve_swap_triggers(a, b)
		candidates.append({
			"a": a,
			"b": b,
			"child": child,
			"gain": float(triggers) * TRIGGER_VALUE,
		})
	candidates.sort_custom(func(x: Dictionary, y: Dictionary) -> bool:
		return float(x["gain"]) > float(y["gain"])
	)

	var best_choice: Array = []
	var best_score := -INF
	var best_raw := -INF
	var alpha := -INF
	for cand in candidates:
		var gain: float = float(cand["gain"])
		var child: BoardLogic = cand["child"]
		var raw: float
		if depth <= 1:
			# The leaf static term for PLAYER is <= 0, so gain is an upper
			# bound on this candidate's raw score; skip hopeless candidates.
			var max_jitter := TIE_BREAK_JITTER if rng != null else 0.0
			if gain + max_jitter <= best_score:
				continue
			raw = gain + _static_eval(child, BoardLogic.PLAYER)
		else:
			raw = gain + _search(child, depth - 1, BoardLogic.PLAYER, alpha - gain, INF)
		var score := raw
		if rng != null:
			score += rng.randf_range(-TIE_BREAK_JITTER, TIE_BREAK_JITTER)
		if score > best_score:
			best_score = score
			best_choice = [cand["a"], cand["b"]]
		if raw > best_raw:
			best_raw = raw
			if best_raw > alpha:
				alpha = best_raw
	return best_choice


## Alpha-beta search from the ENEMY's perspective. `turn` is the side to move
## at `state`. Immediate trigger gains are added at the node where the move is
## made; the returned value excludes any gain already banked by callers.
## At depth <= 0 it returns the leaf static evaluation for `turn`.
static func _search(state: BoardLogic, depth: int, turn: int, alpha: float, beta: float) -> float:
	if depth <= 0:
		return _static_eval(state, turn)
	var swaps := state.valid_swaps()
	if swaps.is_empty():
		return 0.0

	if turn == BoardLogic.ENEMY:
		var best := -INF
		for sw in swaps:
			var a: Vector2i = sw[0]
			var b: Vector2i = sw[1]
			var child := state.clone()
			child.swap_cells(a, b)
			var gain := float(child.resolve_swap_triggers(a, b)) * TRIGGER_VALUE
			# With one ply left the leaf static for PLAYER is <= 0, so this
			# move cannot exceed `best` if its immediate gain already does not.
			if depth <= 1 and gain <= best:
				continue
			var val := gain + _search(child, depth - 1, BoardLogic.PLAYER, alpha - gain, beta - gain)
			if val > best:
				best = val
			if best > alpha:
				alpha = best
			if alpha >= beta:
				break
		return best

	# Full-window player search (no cutoff can happen yet): build and order all
	# replies by immediate gain so strong replies are seen first. For narrow
	# windows, evaluate lazily so a cutoff avoids simulating the other replies.
	if depth <= 1 and alpha <= -INF * 0.5:
		var replies: Array = []
		for sw in swaps:
			var ra: Vector2i = sw[0]
			var rb: Vector2i = sw[1]
			var rchild := state.clone()
			rchild.swap_cells(ra, rb)
			var rgain := -float(rchild.resolve_swap_triggers(ra, rb)) * TRIGGER_VALUE
			replies.append({"child": rchild, "gain": rgain})
		replies.sort_custom(func(x: Dictionary, y: Dictionary) -> bool:
			return float(x["gain"]) < float(y["gain"])
		)
		var full_best := INF
		for entry in replies:
			var fgain: float = float(entry["gain"])
			if fgain >= full_best:
				continue
			var fchild: BoardLogic = entry["child"]
			var fval := fgain + _static_eval(fchild, BoardLogic.ENEMY)
			if fval < full_best:
				full_best = fval
			if full_best < beta:
				beta = full_best
			if alpha >= beta:
				break
		return full_best

	var best_min := INF
	for sw in swaps:
		var a: Vector2i = sw[0]
		var b: Vector2i = sw[1]
		var child := state.clone()
		child.swap_cells(a, b)
		var gain := -float(child.resolve_swap_triggers(a, b)) * TRIGGER_VALUE
		# With one ply left the leaf static for ENEMY is >= 0, so a reply
		# whose immediate gain is already no better than best_min cannot win.
		if depth <= 1 and gain >= best_min:
			continue
		var val := gain + _search(child, depth - 1, BoardLogic.ENEMY, alpha - gain, beta - gain)
		if val < best_min:
			best_min = val
		if best_min < beta:
			beta = best_min
		if alpha >= beta:
			break
	return best_min

## Leaf static evaluation from the ENEMY's perspective. Credits the side to
## move with its best immediate 1-move resolved trigger count, weighted by
## LEAF_STATIC_WEIGHT * TRIGGER_VALUE. Positive when ENEMY is to move,
## negative when PLAYER is to move.
static func _static_eval(state: BoardLogic, turn: int) -> float:
	var best := _best_immediate_triggers(state)
	var signed := float(best) if turn == BoardLogic.ENEMY else -float(best)
	return signed * TRIGGER_VALUE * LEAF_STATIC_WEIGHT


## Maximum resolved trigger count the side to move could earn with one legal
## swap on `state`. Simulates on a scratch clone and restores it from `state`
## before each candidate so `state` itself is never mutated.
static func _best_immediate_triggers(state: BoardLogic) -> int:
	var swaps := state.valid_swaps()
	if swaps.is_empty():
		return 0
	var best := 0
	var work := state.clone()
	var base_seed := state.rng.seed
	var base_state := state.rng.state
	var base_grid: Array = state.grid
	for sw in swaps:
		# Restore the scratch board to `state` exactly (grid + rng state).
		work.grid = base_grid.duplicate(true)
		work.rng.seed = base_seed
		work.rng.state = base_state
		var a: Vector2i = sw[0]
		var b: Vector2i = sw[1]
		work.swap_cells(a, b)
		var triggers := work.resolve_swap_triggers(a, b)
		if triggers > best:
			best = triggers
	return best
