extends Control
## Root scene: owns the run, save file, screen transitions and the help overlay.

const SAVE_PATH := "user://oathfall_save.json"

var run: RunState
var _screen: Control
var _help: HelpOverlay
var _curtain: ColorRect
var _curtain_tween: Tween
var _battle_snapshot: Dictionary = {}
var _pending_node := ""
var _transitioning := false
var _current_kind := ""


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_curtain = ColorRect.new()
	_curtain.color = Color(0.015, 0.012, 0.018, 1.0)
	_curtain.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_curtain.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_curtain.modulate.a = 0.0
	_curtain.z_index = 90
	add_child(_curtain)
	_show_title()


# ---------------------------------------------------------------- SAVE / LOAD

func _read_save() -> Dictionary:
	if not FileAccess.file_exists(SAVE_PATH):
		return {}
	var f := FileAccess.open(SAVE_PATH, FileAccess.READ)
	if f == null:
		return {}
	var parsed = JSON.parse_string(f.get_as_text())
	if typeof(parsed) != TYPE_DICTIONARY:
		return {}
	var d: Dictionary = parsed
	if not d.has("hero_id") or not GameData.HEROES.has(String(d.get("hero_id", ""))):
		return {}
	return d


func _save_run() -> void:
	if run == null:
		return
	var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if f == null:
		return
	f.store_string(JSON.stringify(run.to_dict()))


func _delete_save() -> void:
	if FileAccess.file_exists(SAVE_PATH):
		var dir := DirAccess.open("user://")
		if dir != null:
			dir.remove("oathfall_save.json")


func _continue_info(d: Dictionary) -> String:
	var hero_id := String(d.get("hero_id", "knight"))
	var h: Dictionary = GameData.HEROES[hero_id]
	var lvl := int(d.get("level", 1))
	var cur := String(d.get("current_node", "start"))
	var act_idx := 0
	var found := false
	for nid in GameData.EDGES.get(cur, []):
		if not (d.get("cleared", []) as Array).has(nid):
			act_idx = int(GameData.NODES[nid].act)
			found = true
			break
	if not found and GameData.NODES.has(cur):
		act_idx = int(GameData.NODES[cur].act)
	return "%s  ·  Level %d  ·  %s" % [String(h.name), lvl, String(GameData.ACTS[clampi(act_idx, 0, 2)].name)]


# ---------------------------------------------------------------- TRANSITIONS

func _present(node: Control, music: String = "") -> void:
	if _screen != null and is_instance_valid(_screen):
		remove_child(_screen)
		_screen.queue_free()
	_screen = node
	add_child(node)
	move_child(node, 0)
	if music != "":
		Audio.play_music(music)
	if _curtain_tween != null and _curtain_tween.is_valid():
		_curtain_tween.kill()
	_curtain.modulate.a = 0.92
	_curtain_tween = create_tween()
	_curtain_tween.tween_property(_curtain, "modulate:a", 0.0, 0.38).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)


func _open_help() -> void:
	if _help != null and is_instance_valid(_help):
		return
	_help = HelpOverlay.new()
	_help.closed.connect(func(): _help = null)
	add_child(_help)


# ---------------------------------------------------------------- TITLE

func _show_title() -> void:
	_current_kind = "title"
	var saved := _read_save()
	var has_save := not saved.is_empty()
	var info := ""
	if has_save:
		info = _continue_info(saved)
	var scr := TitleScreen.new(has_save, info)
	scr.start_new_pressed.connect(_on_new_pressed)
	scr.continue_pressed.connect(_on_continue_pressed)
	scr.help_requested.connect(_open_help)
	scr.quit_pressed.connect(_on_quit_pressed)
	_present(scr, "title")


func _on_new_pressed() -> void:
	_show_hero_select()


func _on_continue_pressed() -> void:
	var saved := _read_save()
	if saved.is_empty():
		_show_title()
		return
	if run == null:
		run = RunState.new()
	run.from_dict(saved)
	run.rng.randomize()
	if run.is_final_cleared():
		_show_ending()
	else:
		_show_map()


func _on_quit_pressed() -> void:
	get_tree().quit()


# ---------------------------------------------------------------- HERO SELECT

func _show_hero_select() -> void:
	_current_kind = "hero_select"
	var scr := HeroSelectScreen.new()
	scr.hero_chosen.connect(_on_hero_chosen)
	scr.back_pressed.connect(_show_title)
	_present(scr, "title")


func _on_hero_chosen(hero_id: String) -> void:
	run = RunState.new_run(hero_id)
	run.rng.randomize()
	_battle_snapshot = {}
	_pending_node = ""
	_delete_save()
	_save_run()
	_show_map()


# ---------------------------------------------------------------- MAP

func _show_map() -> void:
	if run == null:
		_show_title()
		return
	if run.is_final_cleared():
		_show_ending()
		return
	_current_kind = "map"
	var scr := MapScreen.new(run)
	scr.node_chosen.connect(_on_map_node_chosen)
	scr.help_requested.connect(_open_help)
	scr.title_requested.connect(_on_map_title_requested)
	_present(scr, "map")


func _on_map_title_requested() -> void:
	_save_run()
	_show_title()


func _on_map_node_chosen(node_id: String) -> void:
	if not GameData.NODES.has(node_id):
		return
	_pending_node = node_id
	var nd: Dictionary = GameData.NODES[node_id]
	if String(nd.type) == "camp":
		_show_camp(node_id)
	else:
		_battle_snapshot = run.snapshot()
		_show_battle(node_id)


# ---------------------------------------------------------------- BATTLE

func _show_battle(node_id: String) -> void:
	_current_kind = "battle"
	_pending_node = node_id
	var scr := BattleScreen.new(run, node_id)
	scr.battle_finished.connect(_on_battle_finished)
	scr.help_requested.connect(_open_help)
	_present(scr, "")


func _on_battle_finished(result: Dictionary) -> void:
	if bool(result.get("victory", false)):
		_on_battle_victory(result)
	else:
		_show_defeat(result)


func _on_battle_victory(result: Dictionary) -> void:
	var gold := int(result.get("gold", 0))
	var xp := int(result.get("xp", 0))
	run.add_gold(gold)
	run.battles_won += 1
	if run.has_relic("saints_ashes"):
		run.heal(10)
	var levels := run.add_xp(xp)
	run.hp = clampi(run.hp, 1, run.max_hp)
	var payload := result.duplicate(true)
	payload["gold"] = gold
	payload["xp"] = xp
	payload["levels"] = levels
	var options := GameData.roll_rewards(run.relics, run.rng)
	_show_reward(payload, options)


func _show_reward(result: Dictionary, options: Array) -> void:
	_current_kind = "reward"
	var scr := RewardScreen.new(run, options, result)
	scr.reward_chosen.connect(_on_reward_chosen.bind(result))
	_present(scr, "")


func _on_reward_chosen(option: Dictionary, result: Dictionary) -> void:
	var kind := String(option.get("kind", "relic"))
	match kind:
		"relic":
			run.add_relic(String(option.get("relic", "")))
		"potion":
			run.potions = mini(run.max_potions, run.potions + 1)
		"heal":
			run.heal(14)
		"gold":
			run.add_gold(22)
	var node_id := String(result.get("node_id", _pending_node))
	run.complete_node(node_id)
	_pending_node = ""
	if node_id == GameData.FINAL_NODE:
		_show_ending()
	else:
		_save_run()
		_show_map()


func _show_defeat(result: Dictionary) -> void:
	_current_kind = "defeat"
	var scr := DefeatScreen.new(result)
	scr.retry_pressed.connect(_on_retry_pressed)
	scr.title_pressed.connect(_on_defeat_title)
	_present(scr, "")


func _on_retry_pressed() -> void:
	if _battle_snapshot.is_empty():
		_show_title()
		return
	run.restore(_battle_snapshot)
	_show_battle(_pending_node)


func _on_defeat_title() -> void:
	_show_title()


# ---------------------------------------------------------------- CAMP

func _show_camp(node_id: String) -> void:
	_current_kind = "camp"
	var scr := CampScreen.new(run, node_id)
	scr.camp_finished.connect(_on_camp_finished.bind(node_id))
	scr.help_requested.connect(_open_help)
	_present(scr, "map")


func _on_camp_finished(node_id: String) -> void:
	run.complete_node(node_id)
	_save_run()
	_show_map()


# ---------------------------------------------------------------- ENDING

func _show_ending() -> void:
	_current_kind = "ending"
	_delete_save()
	var scr := EndingScreen.new(run)
	scr.new_run_pressed.connect(_show_hero_select)
	scr.title_pressed.connect(_show_title)
	_present(scr, "")
