extends SceneTree
## Development tour / visual test harness.
##   DISPLAY=:1 godot --path . --resolution 1600x900 --audio-driver Dummy --script tools/tour_runner.gd

const OUT := "/tmp/opencode/shots"

var main: Control


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(OUT)
	_run.call_deferred()


func _wait(sec: float) -> void:
	await create_timer(sec, true, false, true).timeout


func _capture(name: String) -> void:
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	img.save_png(OUT + "/" + name)
	print("SHOT ", name)


func _screen() -> Control:
	return main.get("_screen") as Control


func _run() -> void:
	root.size = Vector2i(1600, 900)
	var udir := DirAccess.open("user://")
	if udir != null:
		udir.remove("oathfall_save.json")
	await process_frame
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	await _wait(1.6)
	await _capture("t01_title.png")

	# Help overlay
	main.call("_open_help")
	await _wait(0.5)
	await _capture("t02_help.png")
	var help = main.get("_help")
	if help != null:
		help.call("_close")
	await _wait(0.4)

	# Hero select
	main.call("_on_new_pressed")
	await _wait(0.9)
	var hs = _screen()
	hs.call("_on_card_chosen", "ranger")
	await _wait(0.35)
	await _capture("t03_hero_select.png")
	hs.call("_on_confirm")
	await _wait(2.4)
	await _capture("t04_map_start.png")

	# First battle
	main.call("_on_map_node_chosen", "goblin")
	await _wait(1.7)
	var bs = _screen()
	await _capture("t05_battle_start.png")

	# Cast two abilities, then drop center
	bs.call("_on_ability_pressed", 1)
	await _wait(0.35)
	bs.call("_on_ability_pressed", 0)
	await _wait(0.45)
	await _capture("t06_battle_cast.png")
	bs.call("_on_column_clicked", 3)
	await _wait(7.2)
	await _capture("t07_battle_after_turn1.png")

	# Inject a crafted board so we can show hints + an Oathline flash.
	if _screen() == bs and not bool(bs.get("battle_over")):
		var logic: BoardLogic = bs.get("logic")
		# Wait until player's turn is idle (turn == 1 and not busy)
		for i in 30:
			if int(bs.get("turn")) == 1 and not bool(bs.get("busy")):
				break
			await _wait(0.5)
		logic.reset()
		# bottom row: player at 0,1,2 ; enemy at 4,5 ; second row enemy 6 under etc.
		logic.grid[5][0] = BoardLogic.PLAYER
		logic.grid[5][1] = BoardLogic.PLAYER
		logic.grid[5][2] = BoardLogic.PLAYER
		logic.grid[5][4] = BoardLogic.ENEMY
		logic.grid[5][5] = BoardLogic.ENEMY
		logic.grid[4][4] = BoardLogic.ENEMY
		logic.grid[4][3] = BoardLogic.ENEMY
		logic.grid[4][1] = BoardLogic.ENEMY
		logic.grid[5][6] = BoardLogic.ENEMY
		logic.grid[4][6] = BoardLogic.ENEMY
		logic.grid[3][6] = BoardLogic.ENEMY
		logic.grid[3][5] = BoardLogic.ENEMY
		bs.get("_board_view").call("sync_instant", logic)
		bs.call("_update_ui")
		await _wait(0.35)
		await _capture("t08_battle_hints.png")
		bs.call("_on_column_clicked", 3)
		await _wait(0.75)
		await _capture("t09_battle_oathline_flash.png")
		await _wait(6.5)
		await _capture("t10_battle_after_oath.png")

		# Finish the fight and view the reward screen.
		for i in 30:
			if int(bs.get("turn")) == 1 and not bool(bs.get("busy")):
				break
			await _wait(0.5)
		if _screen() == bs and not bool(bs.get("battle_over")):
			bs.set("enemy_hp", 0)
			bs.call("_finish_victory")
			await _wait(1.8)
			await _capture("t11_reward.png")
			var rs = _screen()
			if rs != null and rs.has_method("_on_card_picked"):
				rs.call("_on_card_picked", 0)
				await _wait(0.35)
				await _capture("t12_reward_selected.png")
				rs.call("_on_claim")
				await _wait(1.4)
				await _capture("t13_map_after_battle.png")

	# Camp (jump directly; give gold to show shop)
	var run: RunState = main.get("run")
	run.add_gold(180)
	main.call("_on_map_node_chosen", "camp1")
	await _wait(1.4)
	await _capture("t14_camp.png")
	var cs = _screen()
	if cs != null and cs.has_method("_on_camp_option_picked"):
		cs.call("_on_camp_option_picked", "train")
		await _wait(0.5)
		await _capture("t15_camp_chosen.png")
		cs.call("_on_break_camp")
		await _wait(1.3)

	# Boss battle
	run.current_node = "camp2"
	run.cleared.append("camp2")
	main.call("_on_map_node_chosen", "hollowking")
	await _wait(1.7)
	await _capture("t16_boss_battle.png")
	var boss = _screen()
	if boss != null and boss.has_method("_finish_defeat"):
		boss.set("player_hp", 0)
		boss.call("_finish_defeat", false)
		await _wait(1.7)
		await _capture("t17_defeat.png")

	# Ending
	run.current_node = "hollowking"
	for nid in GameData.NODES:
		if not run.cleared.has(nid):
			run.cleared.append(nid)
	run.battles_won = 6
	run.turns_taken = 42
	run.oathlines_total = 17
	run.level = 5
	run.relics = ["ember_sigil", "aegis_shard", "raven_feather", "hunters_ledger", "twin_fangs", "witchfire_wick"]
	run.gold = 231
	main.call("_show_ending")
	await _wait(1.4)
	await _capture("t18_ending.png")

	print("TOUR DONE")
	quit()
