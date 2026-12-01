class_name Balance
extends RefCounted
## Every tunable number in one place. All values are placeholders — tune freely.
## Items marked OPEN correspond to undecided questions in docs/DESIGN.md.

enum UnitType { LIGHT, HEAVY, KNIGHT }

# --- Map ---------------------------------------------------------------------
const MAP_RADIUS := 8
const HEX_SIZE := 40.0

# --- Terrain yields (per tile, paid to the tile's owner) ---------------------
const TERRAIN_SUPPORT := {
	Terrain.Type.PLAINS: 2,
	Terrain.Type.HILLS: 1,
	Terrain.Type.WOODS: 3,
	Terrain.Type.MOUNTAINS: 0,
}
const TERRAIN_MONEY := {
	Terrain.Type.PLAINS: 5,
	Terrain.Type.HILLS: 8,
	Terrain.Type.WOODS: 3,
	Terrain.Type.MOUNTAINS: 4,
}

# --- Units -------------------------------------------------------------------
const UNITS := {
	UnitType.LIGHT: {
		"name": "Light", "letter": "L", "cost": 8, "support": 1, "train_phases": 0,
		"hp": 30.0, "attack": 5.0, "cooldown": 1.0, "speed": 70.0,
		"terrain": Terrain.Type.WOODS,
	},
	UnitType.HEAVY: {
		"name": "Heavy", "letter": "H", "cost": 14, "support": 1, "train_phases": 0,
		"hp": 55.0, "attack": 6.0, "cooldown": 1.2, "speed": 50.0,
		"terrain": Terrain.Type.HILLS,
	},
	# OPEN: knight recovery. Placeholder: knights take 2 build phases to train.
	UnitType.KNIGHT: {
		"name": "Knight", "letter": "K", "cost": 30, "support": 2, "train_phases": 2,
		"hp": 65.0, "attack": 11.0, "cooldown": 1.1, "speed": 85.0,
		"terrain": Terrain.Type.PLAINS,
	},
}
## Attacker type -> the type it has the counter bonus against.
const BEATS := {
	UnitType.LIGHT: UnitType.HEAVY,
	UnitType.HEAVY: UnitType.KNIGHT,
	UnitType.KNIGHT: UnitType.LIGHT,
}
const COUNTER_MULT := 1.5
const TERRAIN_MULT := 1.3
const ENEMY_STAT_MULT := 1.0

const UNIT_RADIUS := 8.0
const ATTACK_RANGE := 20.0
## How close a friendly must be before an enemy breaks off to fight it.
const ENEMY_ENGAGE_RANGE := 70.0
## OPEN: response radius. Player troops respond to spotted enemies within this many hexes of their castle.
const RESPONSE_RADIUS := 4
## When directed, troops look for targets within this many pixels of the order point.
const ORDER_TARGET_RADIUS := 120.0
const RETARGET_INTERVAL := 0.3

# --- Economy & castles -------------------------------------------------------
const START_MONEY := 80
const STARTING_TROOPS := [UnitType.LIGHT, UnitType.LIGHT, UnitType.HEAVY]
## OPEN: ownership cap growth. Placeholder: base cap, +N per extra player castle.
const PLAYER_TILE_CAP := 9
const CAP_PER_EXTRA_CASTLE := 3

const HOME_CASTLE_HP := 400.0
const CASTLE_HP := 200.0
const LORD_CASTLE_HP := 150.0
const CASTLE_BUILD_COST := 45
const CASTLE_UPGRADE_COST := 50
const CASTLE_MAX_LEVEL := 3
const CASTLE_HP_PER_LEVEL := 100.0
const CASTLE_SUPPORT_PER_LEVEL := 2
## Fraction of max HP castles repair at the start of each build phase.
const CASTLE_REPAIR_PER_PHASE := 0.25
## Placeholder: castles shoot the nearest spotted enemy in range (not in the design yet).
const CASTLE_ATTACK := 6.0
const HOME_CASTLE_ATTACK := 10.0
const CASTLE_ATTACK_PER_LEVEL := 2.0
const CASTLE_ATTACK_COOLDOWN := 1.0
const CASTLE_ATTACK_RANGE := 110.0
## Placeholder: siege is slow — castles take reduced damage from soldiers.
const CASTLE_DAMAGE_TAKEN_MULT := 0.5

# --- Lords -------------------------------------------------------------------
## OPEN: how lords raise troops. Placeholder: lords spend their own land's gold
## automatically, up to their support cap.
const LORD_START_GOLD := 30
## DECIDED: most vassals drift toward 1 knight : 2 heavies : 4 lights. Each lord
## copies this on creation, so individual lords can be given a different mix later.
const LORD_TROOP_RATIO := {UnitType.KNIGHT: 1, UnitType.HEAVY: 2, UnitType.LIGHT: 4}
## OPEN: command time limit. Placeholder: seconds of direct command per lord per wave.
const VASSAL_COMMAND_SECONDS := 12.0

# --- Character traits (apply to the lord, whether from the lord or a retainer) -
## OPEN: retainer effects. Placeholder set.
const TRAITS := {
	"marshal": "+3 troop support",
	"castellan": "+100 castle HP",
	"champion": "+20% troop attack",
	"herald": "+8s of your command time",
	"steward": "+4 gold per phase",
}
const TRAIT_SUPPORT_BONUS := 3
const TRAIT_CASTLE_HP := 100.0
const TRAIT_ATTACK_BONUS := 0.2
const TRAIT_COMMAND_BONUS := 8.0
const TRAIT_INCOME_BONUS := 4

# --- Cards -------------------------------------------------------------------
## OPEN: draws per phase and hand limit.
const STARTING_HAND := 5
const DRAWS_PER_PHASE := 3
const HAND_LIMIT := 8
const LAND_CARDS := {
	Terrain.Type.PLAINS: 10,
	Terrain.Type.HILLS: 7,
	Terrain.Type.WOODS: 7,
	Terrain.Type.MOUNTAINS: 4,
}
const CHARACTERS := [
	["Aldric", "marshal"], ["Brenna", "castellan"], ["Cedric", "champion"],
	["Dunstan", "herald"], ["Elowen", "steward"], ["Fulke", "marshal"],
	["Gisela", "champion"], ["Hamon", "castellan"], ["Isolde", "steward"],
	["Jory", "champion"],
]

# --- Waves -------------------------------------------------------------------
const WAVE_COUNT := 12
const BUILD_PHASE_SECONDS := 45.0
const SPAWN_INTERVAL := 0.35
