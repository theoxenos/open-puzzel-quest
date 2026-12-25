extends Node
## Static game content for OATHFALL: heroes, abilities, enemies, relics, acts and map.

const TITLE := "OATHFALL"
const SUBTITLE := "A Grimdark Match-Three RPG"

const HERO_ORDER: Array[String] = ["knight", "ranger", "sorcerer"]

const HEROES := {
	"knight": {
		"id": "knight",
		"name": "Ser Aldric Vane",
		"epithet": "The Oathbound",
		"role": "Knight of the Ember Watch",
		"portrait": "res://assets/art/hero_knight.png",
		"max_hp": 66,
		"oath_base": 8,
		"aether_start": 4,
		"accent": Color("#e3a64a"),
		"accent_dark": Color("#8c5a22"),
		"emblem": "knight",
		"token_name": "Embersteel",
		"lore": "A veteran of the Salt Wars who swore his final oath to a crown that no longer exists. Where others fall, Aldric holds the line.",
		"passive_name": "Bulwark",
		"passive_desc": "Each of your Oathstrike triggers grants 3 Block.",
		"abilities": ["shield_bash", "lay_on_hands", "iron_vow"],
	},
	"ranger": {
		"id": "ranger",
		"name": "Wren Shadowmoor",
		"epithet": "The Hexbow",
		"role": "Hunter of the Gallowswood",
		"portrait": "res://assets/art/hero_ranger.png",
		"max_hp": 56,
		"oath_base": 10,
		"aether_start": 4,
		"accent": Color("#d9b45a"),
		"accent_dark": Color("#6d6a2c"),
		"emblem": "ranger",
		"token_name": "Thornmark",
		"lore": "The last warden of a forest that the maps have already forgotten. Her arrows are carved from a hangman's tree and never miss an oathbreaker.",
		"passive_name": "Predator",
		"passive_desc": "Your Oathstrikes ignore enemy Block.",
		"abilities": ["pinning_shot", "hunters_mark", "volley"],
	},
	"sorcerer": {
		"id": "sorcerer",
		"name": "Elowen Grimm",
		"epithet": "The Emberwitch",
		"role": "Last Apprentice of the Pyre",
		"portrait": "res://assets/art/hero_sorcerer.png",
		"max_hp": 48,
		"oath_base": 7,
		"aether_start": 4,
		"accent": Color("#f08a45"),
		"accent_dark": Color("#8e3220"),
		"emblem": "sorcerer",
		"token_name": "Pyreturn",
		"lore": "She stole a single ember from the funeral pyre of her masters. It has never stopped burning, and neither has she.",
		"passive_name": "Emberheart",
		"passive_desc": "Your spells deal +2 damage.",
		"abilities": ["arcane_bolt", "siphon_flame", "pyre_of_judgement"],
	},
}

const ABILITIES := {
	"shield_bash": {
		"name": "Shield Bash", "cost": 2, "icon": "shield",
		"desc": "Deal 6 damage and gain 8 Block.",
	},
	"lay_on_hands": {
		"name": "Lay on Hands", "cost": 3, "icon": "sun",
		"desc": "Restore 14 HP.",
	},
	"iron_vow": {
		"name": "Iron Vow", "cost": 3, "icon": "crest",
		"desc": "Gain 12 Block. Your next Oathstrike deals +6 damage.",
	},
	"pinning_shot": {
		"name": "Pinning Shot", "cost": 2, "icon": "arrow",
		"desc": "Deal 8 damage, gain 6 Block, and inflict 2 Weak for 2 turns.",
	},
	"hunters_mark": {
		"name": "Hunter's Mark", "cost": 2, "icon": "eye",
		"desc": "Inflict 2 Vulnerable. Vulnerable foes take +50% damage.",
	},
	"volley": {
		"name": "Volley", "cost": 2, "icon": "arrows",
		"desc": "Your next Oathstrike triggers one extra time.",
	},
	"arcane_bolt": {
		"name": "Arcane Bolt", "cost": 3, "icon": "flame",
		"desc": "Deal 8 damage.",
	},
	"siphon_flame": {
		"name": "Siphon Flame", "cost": 2, "icon": "heart",
		"desc": "Deal 4 damage and restore 4 HP.",
	},
	"pyre_of_judgement": {
		"name": "Pyre of Judgement", "cost": 5, "icon": "sun",
		"desc": "Deal 12 damage and inflict 2 Vulnerable.",
	},
}

const RELIC_ORDER: Array[String] = [
	"ember_sigil", "aegis_shard", "raven_feather", "blighted_chalice",
	"oathkeepers_seal", "thorned_gauntlet", "twin_fangs", "gilded_idol",
	"hunters_ledger", "witchfire_wick", "iron_rose", "executioners_hood",
	"saints_ashes",
]

const RELICS := {
	"ember_sigil": {"name": "Ember Sigil", "rarity": "common", "price": 44, "icon": "flame",
		"desc": "Your Oathstrikes deal +2 damage."},
	"aegis_shard": {"name": "Aegis Shard", "rarity": "common", "price": 44, "icon": "shield",
		"desc": "Gain 4 Block at the start of each of your turns."},
	"thorned_gauntlet": {"name": "Thorned Gauntlet", "rarity": "common", "price": 42, "icon": "gauntlet",
		"desc": "When the enemy completes an Oathline, deal 3 damage per trigger, ignoring Block."},
	"gilded_idol": {"name": "Gilded Idol", "rarity": "common", "price": 46, "icon": "idol",
		"desc": "+5 max HP. Battle gold rewards are increased by 30%."},
	"raven_feather": {"name": "Raven Feather", "rarity": "rare", "price": 60, "icon": "feather",
		"desc": "Gain +1 Aether for every Oathstrike trigger."},
	"blighted_chalice": {"name": "Blighted Chalice", "rarity": "rare", "price": 58, "icon": "chalice",
		"desc": "Each of your Oathstrike triggers restores 2 HP."},
	"oathkeepers_seal": {"name": "Oathkeeper's Seal", "rarity": "rare", "price": 66, "icon": "seal",
		"desc": "Gain +1 Aether at the start of each of your turns."},
	"hunters_ledger": {"name": "Hunter's Ledger", "rarity": "rare", "price": 56, "icon": "book",
		"desc": "Enemies begin each battle with 2 Vulnerable."},
	"witchfire_wick": {"name": "Witchfire Wick", "rarity": "rare", "price": 58, "icon": "wick",
		"desc": "Your spells deal +2 damage and your abilities restore +2 HP."},
	"executioners_hood": {"name": "Executioner's Hood", "rarity": "rare", "price": 62, "icon": "hood",
		"desc": "Your Oathstrikes deal +3 damage to enemies below 35% HP."},
	"twin_fangs": {"name": "Twin Fangs", "rarity": "epic", "price": 78, "icon": "fangs",
		"desc": "The first Oathstrike you trigger each battle triggers one extra time."},
	"iron_rose": {"name": "Iron Rose", "rarity": "epic", "price": 80, "icon": "rose",
		"desc": "Once per battle, when you would fall, survive at 1 HP and gain 8 Block."},
	"saints_ashes": {"name": "Saint's Ashes", "rarity": "epic", "price": 74, "icon": "ashes",
		"desc": "Restore 10 HP after each battle victory."},
}

const RARITY_COLORS := {
	"common": Color("#b9b3a3"),
	"rare": Color("#66b3d9"),
	"epic": Color("#e2aa4b"),
}

const ENEMIES := {
	"goblin": {
		"id": "goblin", "name": "Grikk the Toll-Taker", "epithet": "Goblin Cutthroat",
		"portrait": "res://assets/art/enemy_goblin.png",
		"act": 0, "kind": "normal", "max_hp": 44, "oath_dmg": 7, "oath_block": 0, "oath_heal": 0,
		"oath_poison": 0, "oath_weak": 0,
		"special_name": "Throw Dirt", "special_every": 3, "special_in": 3,
		"special": {"dmg": 4, "weak": 2},
		"special_desc": "Deal 4 damage and inflict 2 Weak for 2 turns.",
		"ai_depth": 1, "gold": 17, "xp": 34, "accent": Color("#8fbf4f"),
	},
	"ghoul": {
		"id": "ghoul", "name": "Marrow-Eater", "epithet": "Grave Ghoul",
		"portrait": "res://assets/art/enemy_ghoul.png",
		"act": 0, "kind": "normal", "max_hp": 50, "oath_dmg": 7, "oath_block": 0, "oath_heal": 3,
		"oath_poison": 0, "oath_weak": 0,
		"special_name": "Rend Flesh", "special_every": 3, "special_in": 3,
		"special": {"dmg": 4, "poison": 2},
		"special_desc": "Deal 4 damage and inflict 2 Blight.",
		"ai_depth": 1, "gold": 17, "xp": 34, "accent": Color("#8fb7c9"),
	},
	"orc": {
		"id": "orc", "name": "Grulnak, Bridge-Tyrant", "epithet": "Orc Warchief",
		"portrait": "res://assets/art/enemy_orc.png",
		"act": 0, "kind": "elite", "max_hp": 76, "oath_dmg": 9, "oath_block": 4, "oath_heal": 0,
		"oath_poison": 0, "oath_weak": 0,
		"special_name": "War Cry", "special_every": 3, "special_in": 3,
		"special": {"dmg": 4, "block": 7},
		"special_desc": "Deal 4 damage and gain 7 Block.",
		"ai_depth": 2, "gold": 50, "xp": 70, "accent": Color("#d8603c"),
	},
	"cultist": {
		"id": "cultist", "name": "Sister Mordra", "epithet": "Plague-Sister",
		"portrait": "res://assets/art/enemy_cultist.png",
		"act": 1, "kind": "normal", "max_hp": 66, "oath_dmg": 6, "oath_block": 0, "oath_heal": 0,
		"oath_poison": 1, "oath_weak": 0,
		"special_name": "Fever Flask", "special_every": 3, "special_in": 3,
		"special": {"dmg": 3, "poison": 3},
		"special_desc": "Deal 3 damage and inflict 3 Blight.",
		"ai_depth": 2, "gold": 28, "xp": 48, "accent": Color("#9ac45a"),
	},
	"barrow": {
		"id": "barrow", "name": "The Barrow Knight", "epithet": "Oathless Dead",
		"portrait": "res://assets/art/enemy_barrow.png",
		"act": 1, "kind": "normal", "max_hp": 78, "oath_dmg": 8, "oath_block": 6, "oath_heal": 0,
		"oath_poison": 0, "oath_weak": 0,
		"special_name": "Grave Grip", "special_every": 3, "special_in": 3,
		"special": {"dmg": 5, "block": 8},
		"special_desc": "Deal 5 damage and gain 8 Block.",
		"ai_depth": 2, "gold": 28, "xp": 48, "accent": Color("#6ea9cf"),
	},
	"ogre": {
		"id": "ogre", "name": "Bolg the Bloated", "epithet": "Plague Ogre",
		"portrait": "res://assets/art/enemy_ogre.png",
		"act": 1, "kind": "elite", "max_hp": 108, "oath_dmg": 9, "oath_block": 0, "oath_heal": 2,
		"oath_poison": 0, "oath_weak": 0,
		"special_name": "Bile Spray", "special_every": 3, "special_in": 3,
		"special": {"dmg": 5, "poison": 3},
		"special_desc": "Deal 5 damage and inflict 3 Blight.",
		"ai_depth": 2, "gold": 68, "xp": 95, "accent": Color("#c1b34c"),
	},
	"adept": {
		"id": "adept", "name": "Cinder-Adept Vey", "epithet": "Pyre Cultist",
		"portrait": "res://assets/art/enemy_adept.png",
		"act": 2, "kind": "normal", "max_hp": 84, "oath_dmg": 8, "oath_block": 0, "oath_heal": 0,
		"oath_poison": 1, "oath_weak": 0,
		"special_name": "Immolate", "special_every": 2, "special_in": 2,
		"special": {"dmg": 5, "poison": 2},
		"special_desc": "Every 2 turns: deal 5 damage and inflict 2 Blight.",
		"ai_depth": 2, "gold": 36, "xp": 62, "accent": Color("#f07a3f"),
	},
	"blackguard": {
		"id": "blackguard", "name": "The Blackguard", "epithet": "Oathsworn Traitor",
		"portrait": "res://assets/art/enemy_blackguard.png",
		"act": 2, "kind": "normal", "max_hp": 96, "oath_dmg": 9, "oath_block": 6, "oath_heal": 0,
		"oath_poison": 0, "oath_weak": 0,
		"special_name": "Dread Decree", "special_every": 3, "special_in": 3,
		"special": {"dmg": 4, "block": 6, "weak": 2},
		"special_desc": "Deal 4 damage, gain 6 Block and inflict 2 Weak.",
		"ai_depth": 2, "gold": 38, "xp": 66, "accent": Color("#8095e0"),
	},
	"hollowking": {
		"id": "hollowking", "name": "Malrec, the Hollow King", "epithet": "The Hollow Crown",
		"portrait": "res://assets/art/enemy_hollowking.png",
		"act": 2, "kind": "boss", "max_hp": 136, "oath_dmg": 10, "oath_block": 4, "oath_heal": 2,
		"oath_poison": 0, "oath_weak": 0,
		"special_name": "Soul Harvest", "special_every": 3, "special_in": 3,
		"special": {"dmg": 7, "heal": 8, "weak": 2},
		"special_desc": "Deal 7 damage, heal 8 HP and inflict 2 Weak.",
		"ai_depth": 2, "gold": 0, "xp": 150, "accent": Color("#63d68e"),
	},
}

const ENEMY_LORE := {
	"goblin": "Grikk charges a toll on the old king's road — payable in teeth. He fights dirty because he has never once fought fair.",
	"ghoul": "It wore a knight's surcoat once. Now it remembers only hunger, and the barrow-earth has made its bite a bitter medicine.",
	"orc": "Grulnak holds the Bridge of Teeth with a warband that answers only to the loudest roar. The bridge is named for what he leaves behind.",
	"cultist": "Sister Mordra preaches that the plague is a door. Her flask-steeped prayers open it a little wider with every breath.",
	"barrow": "An oathless knight who guarded a door beneath the barrow for so long that the door began guarding him. Its witchlight does not flicker.",
	"ogre": "Bolg ate the previous ferryman, the ferry, and most of the ford. The Drowned Marches have been trying to give him back ever since.",
	"adept": "Vey was the first to carry a torch into the Obsidian Keep. The fire took a liking to him and never let go.",
	"blackguard": "He swore the same oath you did, once. Then he learned what the Hollow Crown pays to those who break it.",
	"hollowking": "Malrec was a king who traded his name to live forever. The crown keeps the bargain — and keeps him hungry.",
}

const ACTS := [
	{
		"name": "The Ashen Road", "roman": "Act I",
		"bg": "res://assets/art/battle_road.png",
		"accent": Color("#d9a14a"),
		"desc": "Mud, crows and the smoke of a hundred burned roofs. The Hollow Crown's reach begins here.",
	},
	{
		"name": "The Drowned Marches", "roman": "Act II",
		"bg": "res://assets/art/battle_marsh.png",
		"accent": Color("#7fbfa0"),
		"desc": "A sunken abbey, a plague that walks, and an oathless knight who guards a door better left shut.",
	},
	{
		"name": "The Obsidian Keep", "roman": "Act III",
		"bg": "res://assets/art/battle_keep.png",
		"accent": Color("#e0784f"),
		"desc": "The mountain's black heart. Somewhere above the witchfire, a crown waits for a living head.",
	},
]

## Map nodes. Positions are normalized inside the map board area.
const NODES := {
	"goblin": {"type": "battle", "enemy": "goblin", "act": 0, "label": "Tollgang Camp", "pos": Vector2(0.125, 0.585)},
	"ghoul": {"type": "battle", "enemy": "ghoul", "act": 0, "label": "Gallows Hollow", "pos": Vector2(0.155, 0.775)},
	"orc": {"type": "battle", "enemy": "orc", "act": 0, "label": "Bridge of Teeth", "pos": Vector2(0.300, 0.505)},
	"camp1": {"type": "camp", "act": 0, "label": "The Kindling Camp", "pos": Vector2(0.390, 0.700)},
	"cultist": {"type": "battle", "enemy": "cultist", "act": 1, "label": "Chapel of Spores", "pos": Vector2(0.468, 0.470)},
	"barrow": {"type": "battle", "enemy": "barrow", "act": 1, "label": "The Barrow Gate", "pos": Vector2(0.488, 0.665)},
	"ogre": {"type": "battle", "enemy": "ogre", "act": 1, "label": "The Rotting Ford", "pos": Vector2(0.600, 0.520)},
	"camp2": {"type": "camp", "act": 1, "label": "Lantern Market", "pos": Vector2(0.690, 0.710)},
	"adept": {"type": "battle", "enemy": "adept", "act": 2, "label": "The Cinder Stair", "pos": Vector2(0.757, 0.460)},
	"blackguard": {"type": "battle", "enemy": "blackguard", "act": 2, "label": "Hall of Broken Oaths", "pos": Vector2(0.778, 0.665)},
	"hollowking": {"type": "battle", "enemy": "hollowking", "act": 2, "label": "The Obsidian Throne", "pos": Vector2(0.900, 0.500)},
}

const START_POS := Vector2(0.028, 0.560)

const EDGES := {
	"start": ["goblin", "ghoul"],
	"goblin": ["orc"],
	"ghoul": ["orc"],
	"orc": ["camp1"],
	"camp1": ["cultist", "barrow"],
	"cultist": ["ogre"],
	"barrow": ["ogre"],
	"ogre": ["camp2"],
	"camp2": ["adept", "blackguard"],
	"adept": ["hollowking"],
	"blackguard": ["hollowking"],
	"hollowking": [],
}

const FINAL_NODE := "hollowking"
const POTION_PRICE := 24
const TEMPER_PRICE := 40
const STARTING_GOLD := 20
const STARTING_POTIONS := 1
const POTION_HEAL := 16


func hero(id: String) -> Dictionary:
	return HEROES[id]


func ability(id: String) -> Dictionary:
	return ABILITIES[id]


func enemy(id: String) -> Dictionary:
	return ENEMIES[id]


func relic(id: String) -> Dictionary:
	return RELICS[id]


## Text summary of an enemy's Oathstrike.
func enemy_oath_text(e: Dictionary) -> String:
	var parts: Array[String] = []
	parts.append("%d damage" % int(e.oath_dmg))
	if int(e.oath_block) > 0:
		parts.append("gain %d Block" % int(e.oath_block))
	if int(e.oath_heal) > 0:
		parts.append("heal %d HP" % int(e.oath_heal))
	if int(e.oath_poison) > 0:
		parts.append("inflict %d Blight" % int(e.oath_poison))
	if int(e.oath_weak) > 0:
		parts.append("inflict %d Weak" % int(e.oath_weak))
	return "Oathstrike: " + ", ".join(parts) + "."


func hero_oath_text(h: Dictionary) -> String:
	var text := "Oathstrike: %d damage" % int(h.oath_base)
	match String(h.id):
		"knight":
			text += " and gain 3 Block."
		"ranger":
			text += ", ignoring Block."
		"sorcerer":
			text += "."
	return text


## Returns 3 reward options for a battle victory. Each option is a Dictionary:
## {kind: "relic"|"potion"|"heal"|"gold", relic: id, title, desc, rarity}
func roll_rewards(owned_relics: Array, rng: RandomNumberGenerator) -> Array:
	var pool: Array[String] = []
	for id in RELIC_ORDER:
		if not owned_relics.has(id):
			pool.append(id)
	var picks: Array[String] = []
	# Weighted random by rarity.
	while picks.size() < 3 and pool.size() > 0:
		var weights: Array[float] = []
		var total := 0.0
		for id in pool:
			var w := 1.0
			match String(RELICS[id].rarity):
				"common": w = 5.0
				"rare": w = 3.0
				"epic": w = 1.4
			weights.append(w)
			total += w
		var roll := rng.randf() * total
		var chosen := 0
		for i in weights.size():
			roll -= weights[i]
			if roll <= 0.0:
				chosen = i
				break
		picks.append(pool[chosen])
		pool.remove_at(chosen)
	var results: Array = []
	for id in picks:
		var r: Dictionary = RELICS[id]
		results.append({
			"kind": "relic", "relic": id, "title": r.name,
			"desc": r.desc, "rarity": r.rarity, "icon": r.icon,
		})
	var fillers := [
		{"kind": "potion", "title": "Healing Draught", "desc": "Add one Healing Draught to your pack. Restores 16 HP in battle.", "rarity": "common", "icon": "potion"},
		{"kind": "heal", "title": "Field Dressing", "desc": "Restore 14 HP immediately, then continue your pilgrimage.", "rarity": "common", "icon": "heart"},
		{"kind": "gold", "title": "Coin Purse", "desc": "Gain 22 gold to spend at the next camp.", "rarity": "common", "icon": "coin"},
	]
	var fi := 0
	while results.size() < 3 and fi < fillers.size():
		results.append(fillers[fi])
		fi += 1
	return results


## Camp shop stock: unowned relics plus services. Returns a Dictionary.
func roll_shop(owned_relics: Array, rng: RandomNumberGenerator) -> Dictionary:
	var pool: Array[String] = []
	for id in RELIC_ORDER:
		if not owned_relics.has(id):
			pool.append(id)
	pool.shuffle()
	var relics: Array[String] = []
	for id in pool:
		if relics.size() >= 2:
			break
		relics.append(id)
	return {"relics": relics}

const CAMP_OPTIONS := [
	{"id": "rest", "title": "Rest by the Fire", "desc": "Restore 35% of your maximum HP.", "icon": "camp"},
	{"id": "train", "title": "Sharpen Your Oath", "desc": "Permanently gain +2 Oathstrike damage.", "icon": "sword"},
	{"id": "meditate", "title": "Meditate on Flame", "desc": "Permanently gain +6 maximum HP and heal 6 HP.", "icon": "flame"},
]
