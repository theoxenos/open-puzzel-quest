class_name BattleAI
extends RefCounted
## Lookahead AI for the Hollow side. Negamax-style search with alpha-beta pruning,
## scoring Oathstrike triggers as immediate value and board threats statically.
## The enemy maximizes; the player minimizes.

const WIN_TRIGGER_VALUE := 160.0
const LOSS_TRIGGER_VALUE := 165.0
const INF := 1.0e12


static func choose_column(state: BoardLogic, depth: int = 2, rng: RandomNumberGenerator = null) -> int:
	var moves := state.available_columns()
	if moves.is_empty():
		return -1
	if moves.size() == 1:
		return moves[0]
	depth = clampi(depth, 1, 5)
	# Tactical priorities: always take an immediate Oathstrike win; otherwise,
	# if the player is one drop away from an Oathline, only consider blocking it.
	var enemy_wins := state.winning_moves(BoardLogic.ENEMY)
	var player_wins := state.winning_moves(BoardLogic.PLAYER)
	var candidates: Array[int] = moves
	if not enemy_wins.is_empty():
		candidates = enemy_wins
	elif not player_wins.is_empty():
		candidates = player_wins
	var best_col := candidates[0]
	var best_val := -INF
	for col in candidates:
		var child := state.clone()
		child.place(col, BoardLogic.ENEMY)
		var res := child.resolve_all()
		var val := float(res.enemy_triggers) * WIN_TRIGGER_VALUE - float(res.player_triggers) * LOSS_TRIGGER_VALUE
		if depth > 1:
			val += _search(child, depth - 1, BoardLogic.PLAYER, -INF, INF)
		else:
			val += child.evaluate(BoardLogic.ENEMY)
		if rng != null:
			val += rng.randf_range(-0.6, 0.6)
		if val > best_val:
			best_val = val
			best_col = col
	return best_col


## Returns value from the ENEMY's perspective. `turn` is the side to move.
static func _search(state: BoardLogic, depth: int, turn: int, alpha: float, beta: float) -> float:
	if depth <= 0:
		return state.evaluate(BoardLogic.ENEMY)
	var moves := state.available_columns()
	if moves.is_empty():
		return state.evaluate(BoardLogic.ENEMY)
	if turn == BoardLogic.ENEMY:
		var best := -INF
		for col in moves:
			var child := state.clone()
			child.place(col, BoardLogic.ENEMY)
			var res := child.resolve_all()
			var gain := float(res.enemy_triggers) * WIN_TRIGGER_VALUE - float(res.player_triggers) * LOSS_TRIGGER_VALUE
			var val := gain
			if depth > 1:
				val += _search(child, depth - 1, BoardLogic.PLAYER, alpha, beta)
			else:
				val += child.evaluate(BoardLogic.ENEMY)
			if val > best:
				best = val
			if val > alpha:
				alpha = val
			if alpha >= beta:
				break
		return best
	else:
		var best := INF
		for col in moves:
			var child := state.clone()
			child.place(col, BoardLogic.PLAYER)
			var res := child.resolve_all()
			var gain := float(res.enemy_triggers) * WIN_TRIGGER_VALUE - float(res.player_triggers) * LOSS_TRIGGER_VALUE
			var val := gain
			if depth > 1:
				val += _search(child, depth - 1, BoardLogic.ENEMY, alpha, beta)
			else:
				val += child.evaluate(BoardLogic.ENEMY)
			if val < best:
				best = val
			if val < beta:
				beta = val
			if alpha >= beta:
				break
		return best
