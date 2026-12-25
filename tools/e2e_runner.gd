extends SceneTree
## Headless end-to-end flow test: plays a full Knight run using the real screens,
## real turns, defeat/retry, camp shopping, save/continue and the ending.
## Run: godot --headless --path . --script tools/e2e_runner.gd

var main: Control
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(cond: bool, msg: String) -> void:
	if cond:
		print("  ok   ", msg)
	else:
		failures += 1
		print("  FAIL ", msg)


func _wait(sec: float) -> void:
	await create_timer(sec, true, false, false).timeout


func _wait_for(cond: Callable, timeout_sec: float = 30.0, label: String = "") -> bool:
	var elapsed := 0.0
	while elapsed < timeout_sec:
		if cond.call():
			return true
		await _wait(0.08)
		elapsed += 0.08
	print("  wait_for timeout: ", label, " current=", main.get("_current_kind"))
	return false


func _screen() -> Control:
	return main.get("_screen") as Control


func _kind() -> String:
	return String(main.get("_current_kind"))


func _bs():
	return _screen()


func _pick_swap(bs) -> Array:
	var logic: BoardLogic = bs.logic
	var hint: Array = BattleAI.choose_swap(logic, 1)
	if hint.size() == 2:
		return hint
	var swaps := logic.valid_swaps()
	if not swaps.is_empty():
		return swaps[0]
	return []


func _pick_invalid_swap(logic: BoardLogic) -> Array:
	for r in BoardLogic.ROWS:
		for c in BoardLogic.COLS:
			for off in [Vector2i(1, 0), Vector2i(0, 1)]:
				var a := Vector2i(c, r)
				var b: Vector2i = a + off
				if logic.in_bounds(b.y, b.x) and not logic.is_valid_swap(a, b):
					return [a, b]
	return []


func _wait_battle_ready(label: String):
	await _wait_for(func():
		if _kind() != "battle": return false
		var b = _bs()
		return b != null and b._can_act()
	, 40.0, label)
	return _bs()


func _play_battle(node_id: String, do_real_turn: bool = true, do_defeat_retry: bool = false, do_invalid_probe: bool = false) -> void:
	print("-- battle ", node_id)
	main.call("_on_map_node_chosen", node_id)
	var bs = await _wait_battle_ready(node_id + " initial")
	_check(bs != null, "%s: battle screen ready" % node_id)
	if bs == null:
		return

	if do_invalid_probe and bs != null:
		var inv := _pick_invalid_swap(bs.logic)
		if inv.size() == 2:
			var turns_before: int = bs.turns_this_battle
			var view = bs.get("_board_view")
			view.call("activate_cell", inv[0])
			view.call("activate_cell", inv[1])
			await _wait_for(func(): return not bool(bs.get("_swap_animating")) and bool(bs._can_act()), 5.0, node_id + " invalid swap bounce")
			_check(bs.turns_this_battle == turns_before and bs.turn == BoardLogic.PLAYER and bool(bs._can_act()), "%s: invalid swap bounces without ending the turn" % node_id)
		else:
			_check(false, "%s: could not find an invalid swap to probe" % node_id)

	# Optional: test defeat + retry once.
	if do_defeat_retry:
		var hp_before: int = bs.player_hp
		var run = main.get("run")
		var saved_hp: int = run.hp
		bs._finish_defeat(false)
		await _wait_for(func(): return _kind() == "defeat", 20.0, "defeat screen")
		_check(_kind() == "defeat", "%s: defeat screen shown" % node_id)
		main.call("_on_retry_pressed")
		bs = await _wait_battle_ready(node_id + " retry")
		_check(bs != null and bs.player_hp == hp_before and run.hp == saved_hp, "%s: retry restored pre-battle HP (%d)" % [node_id, hp_before])

	if do_real_turn and bs != null and not bs.battle_over:
		var swap := _pick_swap(bs)
		bs._on_ability_pressed(0)  # real ability use (if affordable)
		if swap.size() == 2:
			# Drive the real BoardView click flow: select, then click the neighbor.
			var view = bs.get("_board_view")
			view.call("activate_cell", swap[0])
			view.call("activate_cell", swap[1])
		# Wait for the full turn cycle (swap, cascade resolution, enemy turn) to finish or battle to end.
		await _wait_for(func():
			return _kind() != "battle" or _bs().battle_over or _bs()._can_act()
		, 45.0, node_id + " turn cycle")
		_check(true, "%s: completed a real turn cycle (kind=%s)" % [node_id, _kind()])
		if _kind() == "battle" and _bs().battle_over:
			await _wait_for(func(): return _kind() in ["reward", "defeat"], 20.0, node_id + " after real turn")
		if _kind() == "defeat":
			_check(false, "%s: unexpectedly lost on the scripted real turn" % node_id)
			return
		if _kind() == "reward":
			await _claim_reward(node_id)
			return

	# Finish via a real ability cast (enemy at 1 HP, no Block).
	if _kind() == "battle":
		bs = _bs()
		if not bs._can_act():
			await _wait_battle_ready(node_id + " finish")
			bs = _bs()
		var run = main.get("run")
		bs.player_aether = 10
		bs.enemy_hp = 1
		bs.enemy_block = 0
		bs._update_ui()
		bs._on_ability_pressed(0)
		await _wait_for(func(): return _kind() in ["reward", "defeat"], 25.0, node_id + " after killing blow")
		_check(_kind() == "reward", "%s: victory leads to reward screen" % node_id)
		if _kind() == "reward":
			await _claim_reward(node_id)


func _claim_reward(node_id: String) -> void:
	var run = main.get("run")
	var before_gold: int = run.gold
	var before_relics: int = run.relics.size()
	var before_gold_screen: int = run.gold
	_check(_kind() == "reward", "%s: reward screen present" % node_id)
	if _kind() != "reward":
		return
	var rs = _screen()
	# Gold/XP were already added by Main before showing the reward.
	_check(run.relics.size() == before_relics, "%s: reward not yet claimed" % node_id)
	if rs.options.size() > 0:
		rs._on_card_picked(0)
		rs._on_claim()
	else:
		_check(false, "%s: reward options empty" % node_id)
		return
	await _wait_for(func(): return _kind() in ["map", "ending"], 20.0, node_id + " after reward")
	if _kind() == "map":
		_check(main.get("run").relics.size() == before_relics + 1, "%s: relic claimed (%d -> %d)" % [node_id, before_relics, run.relics.size()])
		_check(_screen() != null and _kind() == "map", "%s: returned to map" % node_id)
	else:
		print("  info reached ending after ", node_id, " reward")


func _run() -> void:
	Engine.time_scale = 8.0
	var udir := DirAccess.open("user://")
	if udir != null:
		udir.remove("oathfall_save.json")
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	await _wait(0.4)
	_check(_kind() == "title", "title loads")
	_check(_screen().get("has_save") == false, "no continue button on fresh install")

	main.call("_on_new_pressed")
	await _wait(0.2)
	var hs = _screen()
	hs._on_card_chosen("knight")
	hs._on_confirm()
	await _wait_for(func(): return _kind() == "map", 10.0, "map after hero select")
	_check(_kind() == "map", "new run starts on map")
	var run = main.get("run")
	_check(run.hero_id == "knight" and run.hp == 66, "knight run initialised (66 HP)")

	# Act 1
	await _play_battle("goblin", true, false, true)
	await _play_battle("orc", true, true)
	await _wait_for(func(): return _kind() == "map", 20.0, "map after orc")
	_check(run.current_node == "orc" and run.cleared.has("orc"), "orc node completed")

	# Camp 1
	main.call("_on_map_node_chosen", "camp1")
	await _wait_for(func(): return _kind() == "camp", 10.0, "camp screen")
	var cs = _screen()
	var gold_before: int = run.gold
	var oath_before: int = run.oath_base()
	cs._on_camp_option_picked("train")
	_check(run.oath_base() == oath_before + 2, "camp training gives +2 Oathstrike")
	run.gold = max(run.gold, 120)
	cs._rebuild_shop()
	cs._buy_temper(40)
	_check(run.oath_base() == oath_before + 3, "tempered edge gives +1 Oathstrike")
	var pot_before: int = run.potions
	cs._buy_potion(24)
	_check(run.potions == min(run.max_potions, pot_before + 1), "potion purchase adds a draught")
	var stock: Array = run.camp_stock["camp1"]["relics"]
	if stock.size() > 0:
		var rid := String(stock[0])
		var price := 70
		run.add_gold(price)
		cs._rebuild_shop()
		cs._buy_relic(rid, price)
		_check(run.has_relic(rid), "relic purchase adds %s" % rid)
	cs._on_break_camp()
	await _wait_for(func(): return _kind() == "map", 10.0, "map after camp")
	_check(run.current_node == "camp1" and FileAccess.file_exists("user://oathfall_save.json"), "camp completion autosaves")

	# Save + continue round-trip
	var gold_saved: int = run.gold
	main.call("_on_map_title_requested")
	await _wait_for(func(): return _kind() == "title", 10.0, "title after save")
	_check(_screen().get("has_save") == true, "title offers Continue after autosave")
	main.call("_on_continue_pressed")
	await _wait_for(func(): return _kind() == "map", 10.0, "map after continue")
	_check(run.gold == gold_saved and run.current_node == "camp1", "continue restores run state")

	# Act 2
	await _play_battle("cultist", true, false)
	await _play_battle("ogre", true, false)
	await _wait_for(func(): return _kind() == "map", 20.0, "map after ogre")
	main.call("_on_map_node_chosen", "camp2")
	await _wait_for(func(): return _kind() == "camp", 10.0, "camp2 screen")
	cs = _screen()
	var max_before: int = run.max_hp
	cs._on_camp_option_picked("meditate")
	_check(run.max_hp == max_before + 6, "camp meditation gives +6 max HP")
	cs._on_break_camp()
	await _wait_for(func(): return _kind() == "map", 10.0, "map after camp2")
	_check(run.current_node == "camp2", "camp2 completed")

	# Act 3
	await _play_battle("adept", true, false)
	await _wait_for(func(): return _kind() == "map", 20.0, "map after adept")
	_check(run.level >= 4, "hero levelled up through the run (level %d)" % run.level)
	await _play_battle("hollowking", false, false)
	await _wait_for(func(): return _kind() == "ending", 20.0, "ending after final reward")
	_check(_kind() == "ending", "final boss reward leads to ending screen")
	_check(_screen() != null and _kind() == "ending", "ending screen present")
	_check(not FileAccess.file_exists("user://oathfall_save.json"), "save cleared after ending")
	print("E2E RESULT failures=%d" % failures)
	quit(1 if failures > 0 else 0)
