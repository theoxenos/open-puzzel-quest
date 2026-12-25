class_name RunState
extends RefCounted
## Mutable state of a single pilgrimage (run).

var hero_id := "knight"
var level := 1
var xp := 0
var hp := 66
var max_hp := 66
var oath_bonus := 0
var gold := 20
var potions := 1
var max_potions := 3
var relics: Array[String] = []
var current_node := "start"
var cleared: Array[String] = []
var camp_stock := {}          # camp node id -> {"relics": [...], "temper_bought": bool}
var camp_done := {}           # camp node id -> chosen option id
var battles_won := 0
var turns_taken := 0
var oathlines_total := 0
var fallbacks := 0            # Iron Rose / retries
var rng := RandomNumberGenerator.new()


func _init() -> void:
	rng.randomize()


static func new_run(p_hero_id: String) -> RunState:
	var run := RunState.new()
	run.hero_id = p_hero_id
	var h: Dictionary = GameData.HEROES[p_hero_id]
	run.max_hp = int(h.max_hp)
	run.hp = run.max_hp
	run.gold = GameData.STARTING_GOLD
	run.potions = GameData.STARTING_POTIONS
	return run


func hero() -> Dictionary:
	return GameData.HEROES[hero_id]


func xp_needed() -> int:
	return 45 + (level - 1) * 40


func oath_base() -> int:
	return int(hero().oath_base) + oath_bonus


## Adds XP and returns the number of levels gained.
func add_xp(amount: int) -> int:
	xp += amount
	var gained := 0
	while xp >= xp_needed():
		xp -= xp_needed()
		level += 1
		gained += 1
		max_hp += 7
		oath_bonus += 1
		hp = mini(max_hp, hp + 7 + 8)
	return gained


func has_relic(id: String) -> bool:
	return relics.has(id)


func add_relic(id: String) -> void:
	if relics.has(id):
		return
	relics.append(id)
	if id == "gilded_idol":
		max_hp += 5
		hp += 5


func heal(amount: int) -> int:
	var before := hp
	hp = mini(max_hp, hp + amount)
	return hp - before


func add_gold(amount: int) -> void:
	gold = maxi(0, gold + amount)


func can_afford(amount: int) -> bool:
	return gold >= amount


func spend(amount: int) -> bool:
	if gold < amount:
		return false
	gold -= amount
	return true


func available_nodes() -> Array[String]:
	var out: Array[String] = []
	for n in GameData.EDGES.get(current_node, []):
		if not cleared.has(n):
			out.append(n)
	return out


func complete_node(node_id: String) -> void:
	current_node = node_id
	if not cleared.has(node_id):
		cleared.append(node_id)


func is_final_cleared() -> bool:
	return cleared.has(GameData.FINAL_NODE)


func snapshot() -> Dictionary:
	return to_dict(true)


func restore(data: Dictionary) -> void:
	from_dict(data)


## Serialize run. If for_save is true, transient RNG is omitted.
func to_dict(_for_save: bool = false) -> Dictionary:
	return {
		"hero_id": hero_id,
		"level": level,
		"xp": xp,
		"hp": hp,
		"max_hp": max_hp,
		"oath_bonus": oath_bonus,
		"gold": gold,
		"potions": potions,
		"max_potions": max_potions,
		"relics": relics.duplicate(),
		"current_node": current_node,
		"cleared": cleared.duplicate(),
		"camp_stock": camp_stock.duplicate(true),
		"camp_done": camp_done.duplicate(true),
		"battles_won": battles_won,
		"turns_taken": turns_taken,
		"oathlines_total": oathlines_total,
		"fallbacks": fallbacks,
	}


func from_dict(data: Dictionary) -> void:
	hero_id = String(data.get("hero_id", "knight"))
	level = int(data.get("level", 1))
	xp = int(data.get("xp", 0))
	hp = int(data.get("hp", 60))
	max_hp = int(data.get("max_hp", 60))
	oath_bonus = int(data.get("oath_bonus", 0))
	gold = int(data.get("gold", 20))
	potions = int(data.get("potions", 1))
	max_potions = int(data.get("max_potions", 3))
	relics.clear()
	for r in data.get("relics", []):
		relics.append(String(r))
	current_node = String(data.get("current_node", "start"))
	cleared.clear()
	for c in data.get("cleared", []):
		cleared.append(String(c))
	camp_stock = data.get("camp_stock", {}).duplicate(true)
	camp_done = data.get("camp_done", {}).duplicate(true)
	battles_won = int(data.get("battles_won", 0))
	turns_taken = int(data.get("turns_taken", 0))
	oathlines_total = int(data.get("oathlines_total", 0))
	fallbacks = int(data.get("fallbacks", 0))
