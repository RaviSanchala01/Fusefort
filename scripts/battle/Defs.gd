class_name Defs
extends RefCounted
## Static game data for Fuse Fort: units, enemies, stages, perks, chests, card levels.
## Numbers that Ravi may want to tune live are read through LiveOps (fusefort.* keys);
## these are the built-in defaults and must match LiveOps.DEFAULTS.

# --- Units -------------------------------------------------------------------
## target: front (furthest along path) | strongest | unslowed | unpoisoned
## kind: physical (halved by armour) | magic (ignores armour)
const UNITS := {
	"archer": {"name": "Archer", "color": "#2EE6A6", "dmg": 22.0, "interval": 0.55, "target": "front", "kind": "physical",
		"desc": "Fast single shots at the leading monster."},
	"frost": {"name": "Frost", "color": "#4FC3F7", "dmg": 9.0, "interval": 0.85, "target": "unslowed", "kind": "magic",
		"desc": "Slows monsters. More stars = stronger, longer slow."},
	"mage": {"name": "Mage", "color": "#B57BFF", "dmg": 48.0, "interval": 1.25, "target": "strongest", "kind": "magic",
		"desc": "Heavy magic bolts at the toughest monster. Ignores armour."},
	"bomb": {"name": "Bomb", "color": "#FFA62B", "dmg": 30.0, "interval": 1.45, "target": "front", "kind": "physical",
		"desc": "Explodes and hits every monster nearby."},
	"storm": {"name": "Storm", "color": "#FFE14D", "dmg": 20.0, "interval": 0.95, "target": "front", "kind": "physical",
		"desc": "Lightning that chains to more monsters with each star."},
	"venom": {"name": "Venom", "color": "#A3E635", "dmg": 14.0, "interval": 1.0, "target": "unpoisoned", "kind": "magic",
		"desc": "Poisons monsters for 4 s. Great against bosses."},
}
const UNIT_ORDER := ["archer", "frost", "mage", "bomb", "storm", "venom"]
const STARTER_UNITS := ["archer", "frost", "mage", "bomb"]
## Unit unlocked when this stage is first cleared.
const UNLOCK_AT := {"storm": 5, "venom": 11}
const MAX_STAR := 7
## Damage multiplier per star (index = star). A merge uses 2 units, so ~2.15x keeps it worth it.
const STAR_MULT := [0.0, 1.0, 2.15, 4.6, 9.8, 21.0, 45.0, 96.0]

# --- Card levels (meta progression) -------------------------------------------
const MAX_CARD_LEVEL := 12
## To go from level L to L+1 you need COPIES[L] cards and COINS[L] coins.
const CARD_COPIES := [0, 2, 4, 8, 14, 24, 40, 64, 100, 150, 220, 300]
const CARD_COINS := [0, 40, 100, 220, 450, 900, 1600, 2800, 4500, 7000, 11000, 16000]
const CARD_LEVEL_BONUS := 0.15   # +15% damage per card level above 1

# --- In-battle upgrades (gold) -------------------------------------------------
const POWER_MAX := 5
const POWER_COST := [30, 60, 100, 150, 220]
const POWER_BONUS := 0.22        # +22% damage per power level

# --- Enemies ---------------------------------------------------------------------
const ENEMIES := {
	"grunt": {"hp": 1.0, "speed": 95.0, "leak": 1, "mana": 5, "gold": 0, "r": 24.0, "color": "#FF4D6D", "armor": false},
	"runner": {"hp": 0.55, "speed": 165.0, "leak": 1, "mana": 5, "gold": 0, "r": 19.0, "color": "#FF8A3D", "armor": false},
	"brute": {"hp": 3.4, "speed": 62.0, "leak": 2, "mana": 12, "gold": 2, "r": 33.0, "color": "#E0447E", "armor": false},
	"shield": {"hp": 1.7, "speed": 82.0, "leak": 1, "mana": 8, "gold": 1, "r": 26.0, "color": "#6C7BFF", "armor": true},
	"miniboss": {"hp": 18.0, "speed": 52.0, "leak": 6, "mana": 50, "gold": 15, "r": 44.0, "color": "#FF2E63", "armor": false},
	"boss": {"hp": 48.0, "speed": 46.0, "leak": 99, "mana": 120, "gold": 40, "r": 54.0, "color": "#D500F9", "armor": false},
}

# --- Board geometry (simulation space, the view scales it) ------------------------
const BOARD := Vector2(1000, 1040)
const COLS := 4
const ROWS := 3
const CELL := 172.0
const GAP := 14.0
## Perimeter path: up the left side, across the top, down the right side.
const PATH := [Vector2(62, 1010), Vector2(62, 62), Vector2(938, 62), Vector2(938, 1010)]
## Monster speeds were tuned on a 2512-long path; speeds scale so the walk time stays the same.
const BALANCE_PATH_LEN := 2512.0

# --- Stages ------------------------------------------------------------------------
const STAGE_COUNT := 40
const WORLDS := [
	{"name": "Meadow Gate", "bg": "#101935", "accent": "#2EE6A6"},
	{"name": "Frost Pass", "bg": "#0E1C33", "accent": "#4FC3F7"},
	{"name": "Ember Wastes", "bg": "#22101C", "accent": "#FF8A3D"},
	{"name": "Void Citadel", "bg": "#160F2E", "accent": "#B57BFF"},
]


static func world_of(stage: int) -> Dictionary:
	return WORLDS[clampi((stage - 1) / 10, 0, WORLDS.size() - 1)]


static func stage_waves(stage: int) -> int:
	return mini(12, 6 + (stage - 1))


## HP multiplier for a stage (the main difficulty knob).
## Bot-measured (tests/Cliff.tscn): with card level L the bot survives about
## 9.4 x (1 + 0.15 x (L-1)) HP on a normal stage and ~17% less on a boss stage.
## Each stage asks for 85% of that at its "needed level": level 1 up to stage 8, then
## +1 level every ~3.6 stages (level 4 at stage 19, 7 at 30, 10 at 40).
static func needed_level(stage: int) -> float:
	return 1.0 if stage <= 8 else 1.0 + (stage - 8) / 3.6


static func stage_hp_mult(stage: int) -> float:
	var m := 1.0 + (stage - 1) * 1.0
	if stage > 8:
		m = 8.0 * (1.0 + LiveOps.get_float("fusefort.stageHpStep", 0.15) * (needed_level(stage) - 1.0))
	if is_boss_stage(stage):
		m *= 0.83
	return m * LiveOps.get_float("difficulty.multiplier", 1.0)


static func is_boss_stage(stage: int) -> bool:
	return stage % 5 == 0


static func stage_info(stage: int) -> Dictionary:
	return {
		"stage": stage,
		"waves": stage_waves(stage),
		"hp_mult": stage_hp_mult(stage),
		"boss": is_boss_stage(stage),
		"world": world_of(stage),
		"modifier": "",
	}


# --- Daily challenge modifiers -------------------------------------------------------
const MODIFIERS := {
	"swift": {"name": "Swift Horde", "desc": "Monsters move 35% faster."},
	"iron": {"name": "Iron Hide", "desc": "Monsters have +35% HP, waves give +60% gold."},
	"drought": {"name": "Mana Drought", "desc": "Summons cost 40% more mana."},
	"glass": {"name": "Glass Fort", "desc": "Only 8 hearts, but your units deal +40% damage."},
}
const MODIFIER_ORDER := ["swift", "iron", "drought", "glass"]

# --- Roguelike perks (pick 1 of 3 every 4 waves) -------------------------------------
const PERKS := {
	"sharp": {"name": "Sharp Arrows", "desc": "Archer damage +35%", "unit": "archer"},
	"freeze": {"name": "Deep Freeze", "desc": "Frost slows 15% more and hits +60%", "unit": "frost"},
	"arcane": {"name": "Arcane Surge", "desc": "Mage damage +35%", "unit": "mage"},
	"blast": {"name": "Big Blast", "desc": "Bomb radius +35% and damage +20%", "unit": "bomb"},
	"chain": {"name": "Overcharge", "desc": "Storm chains to 2 more monsters", "unit": "storm"},
	"toxic": {"name": "Toxic Cloud", "desc": "Venom damage +45%", "unit": "venom"},
	"well": {"name": "Mana Well", "desc": "+80 mana now, kills give +25% mana", "unit": ""},
	"rush": {"name": "Gold Rush", "desc": "+60 gold now, waves give +40% gold", "unit": ""},
	"fortify": {"name": "Fortify", "desc": "Heal 6 hearts", "unit": ""},
	"thrift": {"name": "Thrifty Summons", "desc": "Summons cost 20% less mana", "unit": ""},
	"crit": {"name": "Critical Eye", "desc": "12% chance to deal double damage", "unit": ""},
	"haste": {"name": "Battle Haste", "desc": "All units attack 12% faster", "unit": ""},
}
const PERK_ORDER := ["sharp", "freeze", "arcane", "blast", "chain", "toxic", "well", "rush", "fortify", "thrift", "crit", "haste"]

# --- Chests -------------------------------------------------------------------------
const CHESTS := {
	"wood": {"name": "Wooden Chest", "copies": 6, "coins": 60, "gems": 0, "color": "#B07A4A"},
	"silver": {"name": "Silver Chest", "copies": 14, "coins": 140, "gems": 0, "color": "#B8C4D6"},
	"gold": {"name": "Gold Chest", "copies": 40, "coins": 420, "gems": 5, "color": "#FFC93C"},
	"epic": {"name": "Epic Chest", "copies": 110, "coins": 1100, "gems": 15, "color": "#B57BFF"},
}
const CHEST_GEM_PRICE := {"gold": 120, "epic": 300}


static func unit_color(id: String) -> Color:
	return Color(UNITS.get(id, {}).get("color", "#FFFFFF"))
