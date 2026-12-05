class_name Balance
extends RefCounted
## Every tunable number in one place. All values are placeholders — tune freely.
## Items marked OPEN correspond to undecided questions in docs/DESIGN.md.

enum UnitType { LIGHT, HEAVY, KNIGHT, CHAMPION }
## The types land trains (champions come only from retainers).
const TROOP_TYPES := [UnitType.LIGHT, UnitType.HEAVY, UnitType.KNIGHT]

# --- Map ---------------------------------------------------------------------
const MAP_RADIUS := 8
const HEX_SIZE := 40.0

# --- Terrain yields (per tile, paid to the tile's owner) ---------------------
## Placeholder, spread wider so where you expand matters: hills and mountains are
## rich, woods poor.
const TERRAIN_MONEY := {
	Terrain.Type.PLAINS: 4,
	Terrain.Type.HILLS: 10,
	Terrain.Type.WOODS: 2,
	Terrain.Type.MOUNTAINS: 8,
}
## Placeholder: movement speed multiplier by the hex a unit is on (fog is 1.0).
## Open plains are fast, so knights shine there; woods and hills are slow going.
const TERRAIN_SPEED := {
	Terrain.Type.PLAINS: 1.2,
	Terrain.Type.HILLS: 0.75,
	Terrain.Type.WOODS: 0.7,
	Terrain.Type.MOUNTAINS: 1.0,
}

# --- Troops from land ---------------------------------------------------------
## DECIDED: troops come from land, not gold. Each owned tile trains toward its own
## per-type quota, one timer per type. DECIDED: quotas cut to about a third (Dec 1)
## so each soldier matters; the split per terrain is a placeholder (knights from plains);
## lights always get more than one slot per tile.
const TERRAIN_QUOTA := {
	Terrain.Type.PLAINS: {UnitType.LIGHT: 2, UnitType.HEAVY: 1, UnitType.KNIGHT: 1},
	Terrain.Type.HILLS: {UnitType.LIGHT: 2, UnitType.HEAVY: 2, UnitType.KNIGHT: 0},
	Terrain.Type.WOODS: {UnitType.LIGHT: 3, UnitType.HEAVY: 1, UnitType.KNIGHT: 0},
	Terrain.Type.MOUNTAINS: {UnitType.LIGHT: 0, UnitType.HEAVY: 0, UnitType.KNIGHT: 0},
}
## DECIDED: a Marshal adds one lance to the lord's quotas, halved with the quota cut
## (Dec 1: was 1 knight, 2 heavies, 4 lights; the knight stays). Placeholder: the
## lance is trained by the lord's castle tile.
const LANCE := {UnitType.LIGHT: 2, UnitType.HEAVY: 1, UnitType.KNIGHT: 1}

# --- Units -------------------------------------------------------------------
## train_turns (DECIDED): one new soldier of that type per this many build phases,
## per tile, while the tile is under quota. Every timer starts at a random point.
const UNITS := {
	UnitType.LIGHT: {
		"name": "Light", "letter": "L", "train_turns": 1,
		"hp": 30.0, "attack": 5.0, "cooldown": 1.0, "speed": 70.0,
		"terrain": Terrain.Type.WOODS,
	},
	UnitType.HEAVY: {
		"name": "Heavy", "letter": "H", "train_turns": 2,
		"hp": 55.0, "attack": 6.0, "cooldown": 1.2, "speed": 50.0,
		"terrain": Terrain.Type.HILLS,
	},
	# DECIDED: knights deal 4x a light's damage (20 per second). OPEN: HP, attack and
	# cooldown; placeholder keeps the old HP and cooldown and sets attack to match.
	UnitType.KNIGHT: {
		"name": "Knight", "letter": "K", "train_turns": 3,
		"hp": 65.0, "attack": 22.0, "cooldown": 1.1, "speed": 85.0,
		"terrain": Terrain.Type.PLAINS,
	},
	# DECIDED: every retainer takes the field as a champion with their lord's troops.
	# If the champion dies, the lord loses that retainer's trait. DECIDED: champions are
	# mounted and out-hit and outlast knights; exact numbers are placeholders.
	UnitType.CHAMPION: {
		"name": "Champion", "letter": "C", "train_turns": 0,
		"hp": 180.0, "attack": 26.0, "cooldown": 1.0, "speed": 85.0,
		"terrain": -1,
	},
}
## Attacker type -> the type it has the counter bonus against (-1: none).
const BEATS := {
	UnitType.LIGHT: UnitType.HEAVY,
	UnitType.HEAVY: UnitType.KNIGHT,
	UnitType.KNIGHT: UnitType.LIGHT,
	UnitType.CHAMPION: -1,
}
const COUNTER_MULT := 1.5
## Favoured-terrain damage bonus (raised from 1.3 so terrain matters more).
const TERRAIN_MULT := 1.5
const ENEMY_STAT_MULT := 1.0

const UNIT_RADIUS := 8.0
const ATTACK_RANGE := 20.0
## How close a friendly must be before an enemy breaks off to fight it.
const ENEMY_ENGAGE_RANGE := 70.0
## OPEN: response radius. Player troops respond to spotted enemies within this many hexes of their castle.
const RESPONSE_RADIUS := 4
## Decided (Dec 4): a Defensive soldier answers enemies within this many hexes of its
## post (or castle), then goes back. Aggressive soldiers use RESPONSE_RADIUS.
const DEFENSIVE_LEASH_HEXES := 1.5
## DECIDED: vassals chase at most this many hexes beyond their lord's land.
const VASSAL_LEASH_HEXES := 1
## When directed, troops look for targets within this many pixels of the order point.
const ORDER_TARGET_RADIUS := 120.0
const RETARGET_INTERVAL := 0.3

# --- Economy & castles -------------------------------------------------------
const START_MONEY := 80
## OPEN: the home tile's starting garrison. Placeholder: the prototype's 2 lights, 1 heavy.
const STARTING_TROOPS := [UnitType.LIGHT, UnitType.LIGHT, UnitType.HEAVY]
## OPEN: gold costs. Placeholders. Land cards are free (DECIDED).
const CLAIM_COST := 5
const GRANT_COST := 5
const RELEASE_COST := 0
## Character cards cost gold whether played as a lord or as a retainer.
const CHARACTER_CARD_COST := 15
## Decided (Dec 3): in the build phase you can buy an extra card from the draw pile for
## this much gold (placeholder), up to your hand limit. Discarding is free.
const DRAW_COST := 5
## OPEN: ownership cap growth. Placeholder: base cap, +N per extra player castle.
const PLAYER_TILE_CAP := 9
const CAP_PER_EXTRA_CASTLE := 3
## Decided (Dec 3): each of your castles at the top level (home included) lets you hold
## this many more tiles. Lords have no land limit, so it only matters for yours.
const CAP_PER_MAX_CASTLE := 3

const HOME_CASTLE_HP := 400.0
const CASTLE_HP := 200.0
const LORD_CASTLE_HP := 150.0
const CASTLE_BUILD_COST := 45
const CASTLE_UPGRADE_COST := 50
const CASTLE_MAX_LEVEL := 3
const CASTLE_HP_PER_LEVEL := 100.0
## DECIDED: every land tile (not castle tiles, which upgrade the castle instead) can be
## raised from level 1 to TILE_MAX_LEVEL with gold from the tile panel, or for free with
## an upgrade event card. Placeholder: cost, and what each level above 1 adds by terrain.
const TILE_UPGRADE_COST := 25
const TILE_MAX_LEVEL := 3
const TILE_LEVEL_BONUS := {
	Terrain.Type.PLAINS: {"gold": 2},
	Terrain.Type.HILLS: {"gold": 2},
	Terrain.Type.WOODS: {"gold": 1},
	Terrain.Type.MOUNTAINS: {"gold": 4},
}
## Decided (Dec 3): the troop quota each upgrade adds, on top of its gold: the first
## entry is level 2, the second level 3. They add up (a level 3 hills has +2 heavies).
const TILE_LEVEL_TROOPS := {
	Terrain.Type.PLAINS: [{UnitType.HEAVY: 1}, {UnitType.KNIGHT: 1}],
	Terrain.Type.HILLS: [{UnitType.HEAVY: 1}, {UnitType.HEAVY: 1}],
	Terrain.Type.WOODS: [{UnitType.LIGHT: 2}, {UnitType.KNIGHT: 1}],
	Terrain.Type.MOUNTAINS: [{}, {}],
}


## The troop quota a terrain's upgrades add by `level` (all levels up to it, added up).
static func level_troops(terrain: int, level: int) -> Dictionary:
	var q := {UnitType.LIGHT: 0, UnitType.HEAVY: 0, UnitType.KNIGHT: 0}
	var steps: Array = TILE_LEVEL_TROOPS.get(terrain, [])
	for i in mini(level - 1, steps.size()):
		for t in steps[i]:
			q[t] += steps[i][t]
	return q


## What going from `level` to the next adds: troops by type (gold is per level).
static func next_level_troops(terrain: int, level: int) -> Dictionary:
	var steps: Array = TILE_LEVEL_TROOPS.get(terrain, [])
	return steps[level - 1] if level - 1 < steps.size() else {}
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
## DECIDED: lords raise troops from their land exactly like you. Their gold pays for
## improvements on their land, church tithes there, and aids. OPEN: starting gold.
const LORD_START_GOLD := 30
## DECIDED: lords upgrade their own castle and land with their own gold each build
## phase (castle first, then their lowest-level, most useful tiles), at the same costs
## as yours. Improvements on their land still come only from cards you play there.
## Placeholder: gold a lord keeps back so they can still pay for those improvements.
const LORD_GOLD_RESERVE := 20
## DECIDED: a newly seated lord arrives with one light and one heavy from the castle
## itself. Their castle tile's timers start at random points like any other tile.
const LORD_STARTING_TROOPS := [UnitType.LIGHT, UnitType.HEAVY]
## OPEN: command time limit. Placeholder: seconds of direct command per lord per wave.
const VASSAL_COMMAND_SECONDS := 12.0

# --- Character traits (apply to the lord, whether from the lord or a retainer) -
## OPEN: retainer effects. Placeholder set.
const TRAITS := {
	"marshal": "+1 lance of troop quota (1 knight, 1 heavy, 2 lights)",
	"castellan": "+100 castle HP",
	"captain": "+20% troop attack",
	"herald": "+8s of your command time",
	"steward": "Pays you 6 gold per phase",
	"bishop": "Tiles yield 125% gold (rounded up)",
	"banneret": "+2 plains. Knights +25% attack",
	"woodsman": "+2 woods. Lights +25% attack",
	"sergeant": "+2 hills. Heavies +25% attack",
	"prospector": "+3 mountains. Mountains +4 gold",
	"pathfinder": "Free. Scouts the 2 nearest tiles",
}
const TRAIT_CASTLE_HP := 100.0
const TRAIT_ATTACK_BONUS := 0.2
const TRAIT_COMMAND_BONUS := 8.0
## DECIDED: stewards pay you directly. Placeholder amount, per steward, per build phase.
const STEWARD_PAYS_YOU := 6
## Decided (Dec 3): a bishop's lord (or you, with a bishop champion) gets this much more
## gold from each of their tiles, rounded up per tile. Stacks per bishop.
const BISHOP_GOLD_BONUS := 0.25
## Decided (Dec 3): some characters bring land cards, added to your hand when they're
## played (as lord, retainer or champion). They're one-offs: played, they leave the deck.
const TRAIT_GIFTS := {
	"banneret": [Terrain.Type.PLAINS, Terrain.Type.PLAINS],
	"woodsman": [Terrain.Type.WOODS, Terrain.Type.WOODS],
	"sergeant": [Terrain.Type.HILLS, Terrain.Type.HILLS],
	"prospector": [Terrain.Type.MOUNTAINS, Terrain.Type.MOUNTAINS, Terrain.Type.MOUNTAINS],
}
## Decided (Dec 3): traits that strengthen one troop type of the holder's soldiers.
## Placeholder size: attack, per trait.
const TRAIT_TROOP_TYPE := {
	"banneret": UnitType.KNIGHT,
	"woodsman": UnitType.LIGHT,
	"sergeant": UnitType.HEAVY,
}
const TRAIT_TROOP_ATTACK := 0.25
## Placeholder: extra gold from each of the holder's mountain tiles, per prospector.
const PROSPECTOR_GOLD := 4
## Characters with these traits cost no gold.
const FREE_TRAITS := ["pathfinder"]
## A pathfinder reveals this many of the unknown hexes nearest where they're played:
## ties go to the hex farthest from your home castle, then clockwise from north.
const PATHFINDER_REVEALS := 2

# --- Cards -------------------------------------------------------------------
## Decided: the hand holds HAND_LIMIT cards (plus reliquaries). Calamities drawn on the
## way don't take a slot.
const HAND_LIMIT := 8
## Decided (Dec 3): you start with this many cards and draw DRAW_PER_PHASE at the
## start of each later build phase (never past the hand limit); more cost DRAW_COST.
const OPENING_HAND := 5
const DRAW_PER_PHASE := 2
## Decided (Dec 1): land is the most common card and characters are rare. Placeholder
## counts: land was 10/7/7/4 (28), then 18/12/12/6; doubled (Dec 3) so land is about two
## thirds of the deck.
const LAND_CARDS := {
	Terrain.Type.PLAINS: 36,
	Terrain.Type.HILLS: 24,
	Terrain.Type.WOODS: 24,
	Terrain.Type.MOUNTAINS: 12,
}
## One character per trait. A name with a title ("Bishop Hugh") is shown as is; others
## are styled "Lord <name>", or with their title from LADIES.
const CHARACTERS := [
	["Aldric", "marshal"], ["Brenna", "castellan"], ["Cedric", "captain"],
	["Dunstan", "herald"], ["Elowen", "steward"], ["Bishop Hugh", "bishop"],
	["Roland", "banneret"], ["Daffyd", "woodsman"], ["Douglass", "sergeant"],
	["Frederick", "prospector"], ["Tristan", "pathfinder"],
]
## Decided (Dec 3): a lord's banner matches their card. One colour per trait (every
## character has their own trait); picked to stand apart from each other, from your blue,
## and from the green land.
const TRAIT_COLORS := {
	"marshal": Color("9b2d2d"),     # Aldric: crimson
	"castellan": Color("6d727d"),   # Brenna: stone grey
	"captain": Color("c26a1f"),     # Cedric: orange
	"herald": Color("4a3fa8"),      # Dunstan: indigo
	"steward": Color("1f7a78"),     # Elowen: teal
	"bishop": Color("7d3f9e"),      # Bishop Hugh: violet
	"banneret": Color("b8962e"),    # Roland: gold
	"woodsman": Color("7a4e26"),    # Daffyd: bark brown
	"sergeant": Color("2f3238"),    # Douglass: charcoal
	"prospector": Color("d8cfb0"),  # Frederick: snow white
	"pathfinder": Color("b03a7a"),  # Tristan: magenta
}
## Characters styled "Lady <name>" rather than "Lord <name>".
const LADIES := ["Brenna", "Elowen"]

## DECIDED: event cards sit in your hand until played; calamities resolve the moment
## they're drawn and are announced with their effect. Which cards, their effects and
## counts are placeholders. "target": where the card is played.
const EVENTS := {
	"aid": {"name": "Aid", "count": 2, "target": "lord",
		"short": "A lord pays you up to 30 gold.",
		"text": "Play on a lord's land: they pay you an aid of up to 30 gold."},
	"muster": {"name": "Muster", "count": 2, "target": "owned",
		"short": "A tile trains 2 turns of troops now.",
		"text": "Play on an owned tile: it trains two turns of troops at once."},
	"harvest": {"name": "Good Harvest", "count": 2, "target": "any",
		"short": "+3 gold per plains you own.",
		"text": "Click to play: +3 gold for every plains tile you own."},
	"fortify": {"name": "Fortify", "count": 1, "target": "castle",
		"short": "Repair a castle fully, +50 HP.",
		"text": "Play on a castle: fully repaired, +50 max HP."},
	# Free upgrades (decided). Placeholder names and counts.
	"drain_fields": {"name": "Drain the Fields", "count": 1, "target": "level", "terrain": Terrain.Type.PLAINS,
		"short": "Upgrade a plains tile free.",
		"text": "Play on a plains tile you own: it goes up a level for free."},
	"terrace_hills": {"name": "Terrace the Hills", "count": 1, "target": "level", "terrain": Terrain.Type.HILLS,
		"short": "Upgrade a hills tile free.",
		"text": "Play on a hills tile you own: it goes up a level for free."},
	"coppice_woods": {"name": "Coppice the Woods", "count": 1, "target": "level", "terrain": Terrain.Type.WOODS,
		"short": "Upgrade a woods tile free.",
		"text": "Play on a woods tile you own: it goes up a level for free."},
	"sink_shaft": {"name": "Sink a Shaft", "count": 1, "target": "level", "terrain": Terrain.Type.MOUNTAINS,
		"short": "Upgrade a mountain tile free.",
		"text": "Play on a mountain tile you own: it goes up a level for free."},
	"master_mason": {"name": "Master Mason", "count": 1, "target": "castle_level",
		"short": "Upgrade one of your castles free.",
		"text": "Play on one of your castles: it goes up a level for free."},
	# Decided (Dec 3): scout, favor and crusade. "anytime": playable during a wave too.
	# Placeholder counts and sizes.
	"scout": {"name": "Scout", "count": 5, "target": "open",
		"short": "Reveal two tiles of unknown land.",
		"text": "Play on an open hex touching known land: it and an open hex beside it are revealed as random terrain."},
	"favor": {"name": "Favor", "count": 2, "target": "lord", "anytime": true,
		"short": "+15s command of one lord's troops.",
		"text": "Play on a lord's land, in the build phase or during a wave: 15 more seconds of command over their troops (this wave, or the next)."},
	"crusade": {"name": "Crusade", "count": 1, "target": "any", "anytime": true,
		"short": "No command limit on vassals for a wave.",
		"text": "Click to play, in the build phase or during a wave: you command every vassal's troops without limit for this wave (or the next, from the build phase)."},
	# Decided (Dec 3): pick one of five random discards back into your hand.
	"hoard": {"name": "Ancient Hoard", "count": 2, "target": "any",
		"short": "Take back one of 5 random discards.",
		"text": "Click to play: five random cards from the discard pile are laid out, and you take one into your hand. Calamities never come back."},
}
const FAVOR_SECONDS := 15.0
## Ancient Hoard: you pick one of this many random cards from the discard pile.
const HOARD_CHOICES := 5
const AID_MAX := 30
const MUSTER_TURNS := 2.0
const HARVEST_PER_PLAINS := 3
const FORTIFY_HP := 50.0

const CALAMITIES := {
	"pay_vassals": {"name": "Pay Your Vassals", "count": 2,
		"short": "Pay each lord 10 gold.",
		"text": "You pay each of your lords 10 gold."},
	"defiance": {"name": "Defiant Vassal", "count": 2,
		"short": "A lord ignores you next wave.",
		"text": "A lord ignores your summons next wave: no command time."},
	"desertion": {"name": "Desertion", "count": 1,
		"short": "A tenth of your troops desert.",
		"text": "A tenth of your own troops (at least one) desert."},
}
const PAY_VASSALS_EACH := 10
const DESERTION_SHARE := 0.1

## DECIDED: improvements are built by playing an improvement card on a tile; the
## tile's owner pays (you on your land, a lord from their own gold). Placeholder:
## one improvement per tile. "terrain": allowed terrains (empty = any passable).
## OPEN: costs, tithe, and the exact size of every effect.
const IMPROVEMENTS := {
	"church": {"name": "Church", "count": 2, "cost": 20, "terrain": [],
		"short": "Faster lights and heavies. 2g tithe.",
		"text": "Lights and heavies here train 1.5× as fast. Owner pays a 2 gold tithe each phase."},
	"agriculture": {"name": "Manor Houses", "count": 2, "cost": 25, "terrain": [],
		"short": "+1 knight slot.",
		"text": "+1 knight quota on this tile."},
	"smithy": {"name": "Smithy", "count": 1, "cost": 25, "terrain": [],
		"short": "Heavies and knights +25% attack.",
		"text": "Heavies and knights raised here get +25% attack."},
	"armorer": {"name": "Armorer", "count": 1, "cost": 25, "terrain": [],
		"short": "Heavies and knights +25% HP.",
		"text": "Heavies and knights raised here get +25% HP."},
	"mine": {"name": "Mine", "count": 2, "cost": 20, "terrain": [Terrain.Type.HILLS, Terrain.Type.MOUNTAINS],
		"short": "+6 gold. Hills or mountains.",
		"text": "+6 gold from this tile. Hills or mountains."},
	"lumber_camp": {"name": "Lumber Camp", "count": 2, "cost": 15, "terrain": [Terrain.Type.WOODS],
		"short": "+5 gold. Woods only.",
		"text": "+5 gold from this tile. Woods only."},
	"reliquary": {"name": "Reliquary", "count": 1, "cost": 20, "terrain": [],
		"short": "No gold or troops here, ever. +1 hand size.",
		"text": "This tile yields no gold and raises no troops, forever. While you own it, your hand holds one more card."},
}
## Placeholder: improvements' HP. Enemies passing within ENEMY_ENGAGE_RANGE attack
## them (soldiers deal CASTLE_DAMAGE_TAKEN_MULT damage, as to castles); they repair
## like castles each build phase. Destroyed improvements are gone.
const IMPROVEMENT_HP := 80.0
const CHURCH_TRAIN_MULT := 1.5
const CHURCH_TITHE := 2
const SMITHY_ATTACK_MULT := 1.25
const ARMORER_HP_MULT := 1.25
const MINE_GOLD := 6
const LUMBER_CAMP_GOLD := 5
## Placeholder: events cost nothing to play.
const EVENT_CARD_COST := 0

# --- Waves -------------------------------------------------------------------
## Decided (Dec 3): 50 waves (was 12). Waves 1-12 are unchanged; after that each wave
## adds LATE_WAVE_EXTRA enemies and makes enemies LATE_WAVE_TOUGHNESS tougher (HP and
## damage), instead of the size formula's steep growth (852 enemies by wave 50).
const WAVE_COUNT := 50
const LATE_WAVE_START := 12
const LATE_WAVE_EXTRA := 3
const LATE_WAVE_TOUGHNESS := 0.02
const BUILD_PHASE_SECONDS := 45.0
## Placeholder: how steeply waves grow (enemies = 2 + 2w + WAVE_GROWTH·w²). Was 1/24
## when armies were bought with gold; retuned for land-raised armies.
const WAVE_GROWTH := 0.3
## Placeholder: seconds between enemies arriving in the same direction (each direction
## spawns in parallel), ± SPAWN_JITTER so they don't march in lockstep. Was 0.15 s
## overall, which landed whole waves at once.
const SPAWN_INTERVAL := 0.8
const SPAWN_JITTER := 0.3
## How far from the edge hex's center an enemy can appear, in pixels.
const SPAWN_SCATTER := 18.0
