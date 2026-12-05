class_name Game
extends Node2D
## Main controller: phases, economy, cards, lords, castles, selection and orders.

signal state_changed

enum Phase { BUILD, WAVE, WON, LOST }

const PLAYER_COLOR := Color("4a7fd4")
## Origin of soldiers no tile raised (starting troops beyond the home tile's quota).
const NO_ORIGIN := Vector2i(9999, 9999)
const LORD_COLORS: Array[Color] = [
	Color("9b59b6"), Color("1abc9c"), Color("e67e22"),
	Color("e84393"), Color("f1c40f"), Color("8d6e63"),
]

@onready var hex_map: HexMap = $HexMap
@onready var castle_layer: Node2D = $Castles
@onready var unit_layer: Node2D = $Units
@onready var hud: Hud = $HUD
@onready var camera: CameraRig = $World/Camera3D

var phase: int = Phase.BUILD
var wave := 0
var build_time_left := 0.0
var money := 0
var deck := Deck.new()
## lord id -> Lord
var lords: Dictionary = {}
var castles: Array[Castle] = []
## Fallen castles by hex, left standing as ruins.
var ruins: Dictionary = {}
## Cards you can still take free from the draw pile this build phase (lost at the wave).
var free_draws := 0
## Ancient Hoard: the discards on offer while you choose one (empty otherwise).
var hoard_choices: Array[Card] = []
var units: Array[Unit] = []
var home_castle: Castle
var next_lord_id := 1
## The wave a Crusade card covers (0 = none): vassal command time doesn't run out.
var crusade_wave := 0
## Your own retainers: character cards played on your castles. Each rides as your
## champion and gives you its trait until the champion falls.
var player_retainers: Array[Card] = []
## hex -> {"owner": int, "progress": {unit type -> float turns}}. Per-tile training
## timers; restarted at a random point whenever the tile changes hands.
var tile_training: Dictionary = {}
## hex -> improvement id (Balance.IMPROVEMENTS). Improvements belong to the tile and
## stay when it changes hands.
var improvements: Dictionary = {}
## hex -> Improvement node (what enemies attack).
var improvement_nodes: Dictionary = {}

var selected_card := -1
var selected_hex := Vector2i.ZERO
var has_selected_hex := false
var selected_units: Array[Unit] = []
var debug_overlay := false
## Debug: gold never runs out (F2). Your real gold is kept and given back when it's off.
var debug_infinite_gold := false
## Debug: the build phase never ends on its own (F3); start the wave with Space.
var debug_infinite_build := false
const DEBUG_GOLD := 99999
var _gold_before_debug := 0
var sfx: Sfx
var _fx_layer: Node3D
const MAX_FX := 40

var message := ""
## Why the selected card can't be played on the hex under the mouse ("" if it can, or
## no card is selected). The HUD shows it beside the cursor.
var hover_reason := ""
var message_time_left := 0.0

## The seed this game was dealt from. Restart replays it (same deck order and map
## luck); New game rolls a fresh one.
static var run_seed := 0
## Set before reloading the scene to replay `run_seed` instead of rolling a new one.
static var replay_next := false
## Set before reloading the scene to start the tutorial instead of a normal game.
static var tutorial_next := false
const TUTORIAL_SEED := 20261204

## The running tutorial (null in a normal game, or once it's finished or skipped).
var tutorial: Tutorial = null
## How many times the player has done each kind of thing ("stance", "post", "event",
## ...). The tutorial watches these to know when a step is done.
var tally: Dictionary = {}

var _spawn_queue: Array = []
## Living soldiers bucketed into GRID_CELL-px squares, so crowd checks only look at
## soldiers nearby. Rebuilt at most once per physics tick (see _refresh_unit_grid).
## At least two soldier radii, so overlapping soldiers are in the same or touching cells.
const GRID_CELL := 20.0
const SEPARATE_OFFSETS: Array[Vector2i] = [Vector2i(0, 0), Vector2i(1, 0), Vector2i(-1, 1), Vector2i(0, 1), Vector2i(1, 1)]
var _grid: Dictionary = {}
var _live_enemies: Array = []
var _grid_tick := -1
## Seconds since the wave began (spawn entries come due by their "at").
var _wave_clock := 0.0
var _mouse_down := false
## The current left press is the second of a double-click.
var _double_click := false
var _dragging := false
var _drag_start := Vector2.ZERO


func _ready() -> void:
	# Runs after every soldier has moved (see _physics_process).
	process_physics_priority = 100
	var tutorial_run := tutorial_next
	tutorial_next = false
	if tutorial_run:
		run_seed = TUTORIAL_SEED
	elif not replay_next:
		run_seed = randi()
	replay_next = false
	seed(run_seed)
	sfx = Sfx.new()
	add_child(sfx)
	_fx_layer = Node3D.new()
	add_child(_fx_layer)
	hex_map.owner_colors[HexMap.PLAYER] = PLAYER_COLOR
	hex_map.place_tile(HexMap.HOME, Terrain.Type.PLAINS, HexMap.PLAYER)
	home_castle = _create_castle(HexMap.HOME, HexMap.PLAYER, Balance.HOME_CASTLE_HP, true)
	# Starting troops fill the home tile's quota first; any beyond it are a one-off
	# gift that no tile replaces.
	for t in Balance.STARTING_TROOPS:
		var fits: bool = tile_troops(HexMap.HOME)[t] < tile_quota(HexMap.HOME)[t]
		_spawn_friendly(t, home_castle, HexMap.HOME if fits else NO_ORIGIN)
	money = Balance.START_MONEY
	deck.hand_limit = hand_limit()
	if tutorial_run:
		tutorial = Tutorial.new()
		tutorial.game = self
		tutorial.setup_deck()
	else:
		deck.draw(Balance.OPENING_HAND, false)
	hud.setup(self)
	if tutorial != null:
		add_child(tutorial)
	_begin_build_phase(true)


func _process(delta: float) -> void:
	message_time_left -= delta
	_update_hover()
	if debug_infinite_gold and money < DEBUG_GOLD:
		money = DEBUG_GOLD
		state_changed.emit()
	match phase:
		Phase.BUILD:
			if not build_timer_frozen():
				build_time_left -= delta
			if build_time_left <= 0.0:
				start_wave()
		Phase.WAVE:
			_wave_clock += delta
			while not _spawn_queue.is_empty() and _spawn_queue[0]["at"] <= _wave_clock:
				var entry: Dictionary = _spawn_queue.pop_front()
				spawn_enemy(entry["type"], entry["pos"])
			_tick_vassal_command(delta)
			if _spawn_queue.is_empty() and enemies().is_empty():
				_end_wave()


func _physics_process(_delta: float) -> void:
	if is_running():
		_separate_units()


func spawn_fx(kind: int, pos: Vector2, color: Color) -> void:
	# In a big brawl, skip sparks rather than pile up hundreds of effects.
	if kind == Fx.Kind.SPARK and _fx_layer.get_child_count() > MAX_FX:
		return
	var fx := Fx.new()
	fx.kind = kind
	fx.color = color
	fx.position = View3D.to3(pos, 0.3 if kind != Fx.Kind.RING else 0.05)
	if kind == Fx.Kind.RING:
		fx.life = 0.9
	_fx_layer.add_child(fx)


func is_running() -> bool:
	return phase == Phase.BUILD or phase == Phase.WAVE


## The build phase doesn't count down: unlimited build time, or the tutorial (where
## you start each wave yourself).
func build_timer_frozen() -> bool:
	return debug_infinite_build or tutorial_running()


func tutorial_running() -> bool:
	return tutorial != null and tutorial.active


## The lowest a castle's HP can go: in the tutorial castles can't fall.
func castle_floor(c: Castle) -> float:
	return c.max_hp * Tutorial.CASTLE_FLOOR if tutorial_running() else 0.0


func _tally(key: String) -> void:
	tally[key] = tally.get(key, 0) + 1


# --- Phases ------------------------------------------------------------------

func _begin_build_phase(first := false) -> void:
	phase = Phase.BUILD
	build_time_left = Balance.BUILD_PHASE_SECONDS
	for u in units:
		u.clear_order()
	if not first:
		money += income(HexMap.PLAYER)
		for lord in lords.values():
			lord.gold += income(lord.id)
		_lords_invest()
		_tick_land_training()
		for u in units:
			if u.side == Unit.Side.FRIENDLY:
				u.hp = u.max_hp
		for c in castles:
			c.repair(Balance.CASTLE_REPAIR_PER_PHASE)
		for imp in improvement_nodes.values():
			imp.repair(Balance.CASTLE_REPAIR_PER_PHASE)
	if first:
		notify("Build phase — wave %d is coming" % (wave + 1))
	else:
		# The new cards wait on the draw pile until you click for them.
		deck.hand_limit = hand_limit()
		free_draws = Balance.DRAW_PER_PHASE
		notify("Build phase — wave %d is coming. Click the draw pile for your %d new cards." % [wave + 1, free_draws])
	state_changed.emit()


func start_wave() -> void:
	if phase != Phase.BUILD:
		return
	if not hoard_choices.is_empty():
		notify("Choose a card from the Ancient Hoard before the wave starts.")
		return
	if tutorial_running() and wave >= Tutorial.LAST_WAVE:
		notify("The tutorial is over. Choose Keep playing this realm (or New game) first.")
		return
	wave += 1
	phase = Phase.WAVE
	selected_card = -1
	free_draws = 0
	_spawn_queue = Waves.build_spawn_queue(wave, hex_map,
		tutorial.wave_composition(wave) if tutorial_running() else {})
	if tutorial_running() and units_of(HexMap.PLAYER).is_empty():
		# The tutorial can't be lost: with no soldiers left, the household rides out.
		for t in Tutorial.HOUSEHOLD:
			_spawn_friendly(t, home_castle, NO_ORIGIN)
		notify("Sir Guillaume's household rides out to hold the keep")
	_wave_clock = 0.0
	for lord in lords.values():
		# A defiant lord gives no time at all; any favor waits for a wave they answer.
		lord.command_time_left = 0.0 if lord.defiant else vassal_command_duration(lord) + lord.favor_bonus
		if not lord.defiant:
			lord.favor_bonus = 0.0
		if lord.defiant:
			notify("%s ignores your summons this wave" % lord.lord_name)
		lord.defiant = false
	sfx.play_ui("horn")
	notify("Wave %d has begun" % wave)
	state_changed.emit()


func _end_wave() -> void:
	if wave >= Balance.WAVE_COUNT:
		phase = Phase.WON
		sfx.play_ui("victory")
		hud.show_end(true)
		state_changed.emit()
		return
	_begin_build_phase()


func enemies_remaining() -> int:
	return enemies().size() + _spawn_queue.size()


# --- Units -------------------------------------------------------------------

func enemies() -> Array:
	var out: Array = []
	for u in units:
		if u.side == Unit.Side.ENEMY and u.alive:
			out.append(u)
	return out


## Living enemies as of this physics tick (shared; don't modify).
func live_enemies() -> Array:
	_refresh_unit_grid()
	return _live_enemies


## Living soldiers of either side within `radius` of `pos` (plus some a little beyond:
## callers check the exact distance).
func units_near(pos: Vector2, radius: float) -> Array:
	_refresh_unit_grid()
	var out: Array = []
	var c := _grid_cell(pos)
	var r := ceili(radius / GRID_CELL)
	for dx in range(-r, r + 1):
		for dy in range(-r, r + 1):
			var cell = _grid.get(c + Vector2i(dx, dy))
			if cell != null:
				out.append_array(cell)
	return out


## Living soldiers within about `pad` of the segment a-b.
func units_near_segment(a: Vector2, b: Vector2, pad: float) -> Array:
	_refresh_unit_grid()
	var seen: Dictionary = {}
	var out: Array = []
	var r := ceili(pad / GRID_CELL)
	var steps := maxi(1, ceili(a.distance_to(b) / GRID_CELL))
	for i in steps + 1:
		var c := _grid_cell(a.lerp(b, float(i) / steps))
		for dx in range(-r, r + 1):
			for dy in range(-r, r + 1):
				var k := c + Vector2i(dx, dy)
				if seen.has(k):
					continue
				seen[k] = true
				var cell = _grid.get(k)
				if cell != null:
					out.append_array(cell)
	return out


## Pushes overlapping soldiers apart, once per tick after they've all moved. Each pair
## is looked at once: a cell against itself and half its neighbours.
func _separate_units() -> void:
	_grid_tick = -1
	_refresh_unit_grid()
	var min_d := Balance.UNIT_RADIUS * 2.0
	for k: Vector2i in _grid:
		var cell: Array = _grid[k]
		for off in SEPARATE_OFFSETS:
			var other = cell if off == Vector2i.ZERO else _grid.get(k + off)
			if other == null:
				continue
			for i in cell.size():
				var a: Unit = cell[i]
				for j in range(i + 1 if off == Vector2i.ZERO else 0, other.size()):
					var b: Unit = other[j]
					var d := a.position - b.position
					var l := d.length()
					if l >= min_d:
						continue
					var away := d / l if l > 0.01 else Vector2.RIGHT.rotated(randf() * TAU)
					var push := away * (min_d - l) * 0.5
					if hex_map.is_passable_at(a.position + push, a.explored_only()):
						a.position += push
					if hex_map.is_passable_at(b.position - push, b.explored_only()):
						b.position -= push
	_grid_tick = -1


func _grid_cell(p: Vector2) -> Vector2i:
	return Vector2i(floori(p.x / GRID_CELL), floori(p.y / GRID_CELL))


func _refresh_unit_grid() -> void:
	var tick := Engine.get_physics_frames()
	if tick == _grid_tick:
		return
	_grid_tick = tick
	_grid.clear()
	_live_enemies.clear()
	for u in units:
		if not u.alive:
			continue
		if u.side == Unit.Side.ENEMY:
			_live_enemies.append(u)
		var k := _grid_cell(u.position)
		var cell = _grid.get(k)
		if cell == null:
			_grid[k] = [u]
		else:
			cell.append(u)


func friendlies() -> Array:
	var out: Array = []
	for u in units:
		if u.side == Unit.Side.FRIENDLY and u.alive:
			out.append(u)
	return out


func units_of(owner_id: int) -> Array:
	var out: Array = []
	for u in units:
		if u.side == Unit.Side.FRIENDLY and u.owner_id == owner_id and u.alive:
			out.append(u)
	return out


func units_at(castle: Castle) -> Array:
	var out: Array = []
	for u in units:
		if u.side == Unit.Side.FRIENDLY and u.home_castle == castle and u.alive:
			out.append(u)
	return out


## `origin` is the tile whose quota this soldier fills.
func _spawn_friendly(type: int, castle: Castle, origin: Vector2i) -> Unit:
	var u := Unit.new()
	u.setup(self, Unit.Side.FRIENDLY, type, castle.owner_id, castle, owner_color(castle.owner_id))
	u.origin_hex = origin
	if type == Balance.UnitType.HEAVY or type == Balance.UnitType.KNIGHT:
		match improvements.get(origin, ""):
			"smithy":
				u.attack *= Balance.SMITHY_ATTACK_MULT
			"armorer":
				u.max_hp *= Balance.ARMORER_HP_MULT
				u.hp = u.max_hp
	u.idle_offset = idle_slot(castle)
	u.position = castle.position + u.idle_offset
	unit_layer.add_child(u)
	units.append(u)
	_grid_tick = -1
	return u


func spawn_enemy(type: int, pos: Vector2) -> Unit:
	var u := Unit.new()
	u.setup(self, Unit.Side.ENEMY, type, -1, null, Unit.ENEMY_COLOR)
	u.position = pos
	unit_layer.add_child(u)
	units.append(u)
	_grid_tick = -1
	return u


## Where a soldier waits at a castle: rings around it, skipping spots on mountains
## (big garrisons spill into neighbouring hexes).
func idle_slot(castle: Castle) -> Vector2:
	var i := units_at(castle).size()
	for step in 64:
		var n := i + step
		var ring := int(n / 8.0)
		var offset := Vector2.RIGHT.rotated(n * TAU / 8.0 + ring * 0.4) * (24.0 + ring * 14.0)
		if hex_map.is_passable_at(castle.position + offset, true):
			return offset
	return Vector2.ZERO


func on_unit_died(u: Unit) -> void:
	units.erase(u)
	if u.champion_card != null and lords.has(u.owner_id):
		_champion_died(lords[u.owner_id], u.champion_card)
	elif u.champion_card != null and u.owner_id == HexMap.PLAYER:
		_player_champion_died(u.champion_card)
	if selected_units.has(u):
		selected_units.erase(u)
		state_changed.emit()


## True while a Crusade lets you command every vassal's troops without limit.
func crusading() -> bool:
	return phase == Phase.WAVE and crusade_wave == wave


func _tick_vassal_command(delta: float) -> void:
	if crusading():
		return
	for lord in lords.values():
		var commanded := false
		for u in units_of(lord.id):
			if u.has_order:
				commanded = true
				break
		if not commanded:
			continue
		lord.command_time_left = maxf(0.0, lord.command_time_left - delta)
		if lord.command_time_left <= 0.0:
			for u in units_of(lord.id):
				u.clear_order()
			notify("%s's troops return to their lord's command" % lord.lord_name)


# --- Castles -----------------------------------------------------------------

func _create_castle(hex: Vector2i, owner_id: int, hp: float, home: bool) -> Castle:
	if ruins.has(hex):
		(ruins[hex] as Castle).queue_free()
		ruins.erase(hex)
	var c := Castle.new()
	c.game = self
	c.hex = hex
	c.owner_id = owner_id
	c.is_home = home
	c.max_hp = hp
	c.hp = hp
	c.color = owner_color(owner_id)
	# On a castle tile the castle stands at its keep (a hilltop), not the hex middle.
	c.position = hex_map.castle_site(hex)
	c.fallen.connect(_on_castle_fallen)
	castle_layer.add_child(c)
	castles.append(c)
	hex_map.castle_hexes[hex] = 1
	# A castle tile grows through the castle's level, not the land's: any land upgrades
	# go (otherwise their gold and troops would count on top of the castle's).
	hex_map.levels.erase(hex)
	return c


func castle_at(hex: Vector2i) -> Castle:
	for c in castles:
		if c.hex == hex and c.alive:
			return c
	return null


func nearest_castle(pos: Vector2) -> Castle:
	var best: Castle = null
	var best_d := INF
	for c in castles:
		if c.alive and c.position.distance_squared_to(pos) < best_d:
			best_d = c.position.distance_squared_to(pos)
			best = c
	return best


## Nearest castle (by straight-line distance) that can actually be walked to.
## `explored_only`: the path may not cross the fog (see Unit.explored_only).
func nearest_reachable_castle(pos: Vector2, explored_only := false) -> Castle:
	var list: Array = []
	for c in castles:
		if c.alive:
			list.append(c)
	list.sort_custom(func(a, b): return a.position.distance_squared_to(pos) < b.position.distance_squared_to(pos))
	for c in list:
		if not hex_map.find_path(pos, c.position, explored_only).is_empty():
			return c
	return null


func player_castles() -> Array:
	var out: Array = []
	for c in castles:
		if c.alive and c.owner_id == HexMap.PLAYER:
			out.append(c)
	return out


## A fallen castle stays on the map as a darkened ruin (its tile keeps the castle's
## ground) until a new castle is built there; it no longer counts as a castle.
func _on_castle_fallen(c: Castle) -> void:
	castles.erase(c)
	ruins[c.hex] = c
	spawn_fx(Fx.Kind.RING, c.position, Color.WHITE)
	sfx.play("fall", c.position, 0.0)
	if c.is_home:
		phase = Phase.LOST
		sfx.play_ui("defeat")
		hud.show_end(false)
		state_changed.emit()
		return
	if c.owner_id > 0 and lords.has(c.owner_id):
		var lord: Lord = lords[c.owner_id]
		for h in hex_map.tiles_owned_by(lord.id):
			hex_map.set_tile_owner(h, HexMap.NO_OWNER)
		for u in units_of(lord.id):
			u.die()
		lords.erase(lord.id)
		notify("%s has fallen. Their land lies fallow." % lord.title())
	else:
		for u in units_at(c):
			u.reassign(home_castle, idle_slot(home_castle))
		notify("One of your castles has fallen")
	state_changed.emit()


# --- Economy -----------------------------------------------------------------

func owner_color(owner_id: int) -> Color:
	if owner_id == HexMap.PLAYER:
		return PLAYER_COLOR
	if lords.has(owner_id):
		return (lords[owner_id] as Lord).color
	return Color.GRAY


func owner_name(owner_id: int) -> String:
	if owner_id == HexMap.PLAYER:
		return "You"
	if lords.has(owner_id):
		return (lords[owner_id] as Lord).title()
	return "Unowned"


## Gold an owner collects each build phase: their tiles' gold (adjusted by
## improvements, less church tithes), plus — for you — what your stewards pay.
func income(owner_id: int) -> int:
	var total := 0
	for h in hex_map.tiles_owned_by(owner_id):
		total += tile_gold(h)
	if owner_id == HexMap.PLAYER:
		for lord in lords.values():
			total += Balance.STEWARD_PAYS_YOU * lord.count_trait("steward")
		total += Balance.STEWARD_PAYS_YOU * player_trait("steward")
	return total


## A tile's gold for its owner after improvements (can be negative with a church tithe).
func tile_gold(hex: Vector2i) -> int:
	var t := hex_map.terrain_at(hex)
	var gold: int = Balance.TERRAIN_MONEY[t] + Balance.TILE_LEVEL_BONUS[t]["gold"] * (hex_map.level_of(hex) - 1)
	match improvements.get(hex, ""):
		"mine":
			gold += Balance.MINE_GOLD
		"lumber_camp":
			gold += Balance.LUMBER_CAMP_GOLD
		"church":
			gold -= Balance.CHURCH_TITHE
		"reliquary":
			gold = 0
	var owner := hex_map.owner_of(hex)
	if t == Terrain.Type.MOUNTAINS and gold > 0:
		gold += Balance.PROSPECTOR_GOLD * trait_count(owner, "prospector")
	if gold > 0:
		gold = ceili(gold * gold_mult(owner))
	return gold


## Multiplier on an owner's tile gold from their bishops (a lord's own trait and
## retainers, or your champions).
func gold_mult(owner_id: int) -> float:
	return 1.0 + Balance.BISHOP_GOLD_BONUS * trait_count(owner_id, "bishop")


## How many of an owner's characters carry trait `t`: a lord's own and their
## retainers', or your champions'.
func trait_count(owner_id: int, t: String) -> int:
	if owner_id == HexMap.PLAYER:
		return player_trait(t)
	if lords.has(owner_id):
		return (lords[owner_id] as Lord).count_trait(t)
	return 0


## Your hand size: the base limit plus one per reliquary on land you own.
func hand_limit() -> int:
	var n := Balance.HAND_LIMIT
	for h in hex_map.tiles_owned_by(HexMap.PLAYER):
		if improvements.get(h, "") == "reliquary":
			n += 1
	return n


# --- Troops from land --------------------------------------------------------

## How many of each type this tile can keep in the field for its owner.
func tile_quota(hex: Vector2i) -> Dictionary:
	var terrain := hex_map.terrain_at(hex)
	var q: Dictionary = (Balance.TERRAIN_QUOTA[terrain] as Dictionary).duplicate()
	var from_levels := Balance.level_troops(terrain, hex_map.level_of(hex))
	for t in q:
		q[t] += from_levels[t]
	if improvements.get(hex, "") == "reliquary":
		# A reliquary soaks up the tile's troops as well as its gold.
		for t in q:
			q[t] = 0
	var owner_id := hex_map.owner_of(hex)
	if owner_id == HexMap.NO_OWNER:
		return q
	var c := castle_at(hex)
	if c != null and c.owner_id == owner_id:
		# Decided (Dec 3): castle levels add the same troops as land levels on that terrain.
		var from_castle := Balance.level_troops(terrain, c.level)
		for t in q:
			q[t] += from_castle[t]
	var lord: Lord = lords.get(owner_id)
	if lord != null and lord.castle != null and lord.castle.hex == hex:
		var lances := lord.count_trait("marshal")
		for t in q:
			q[t] += Balance.LANCE[t] * lances
	if owner_id == HexMap.PLAYER and hex == HexMap.HOME:
		for t in q:
			q[t] += Balance.LANCE[t] * player_trait("marshal")
	if improvements.get(hex, "") == "agriculture":
		q[Balance.UnitType.KNIGHT] += 1
	return q


## Living soldiers of the tile's current owner that this tile raised, by type.
func tile_troops(hex: Vector2i) -> Dictionary:
	var counts := {}
	for t in Balance.TROOP_TYPES:
		counts[t] = 0
	for u in units_of(hex_map.owner_of(hex)):
		if u.origin_hex == hex and counts.has(u.type):
			counts[u.type] += 1
	return counts


## The tile's training timers (turns of progress per type), restarted at random
## points if the tile has changed hands since they were last used.
func tile_progress(hex: Vector2i) -> Dictionary:
	var owner_id := hex_map.owner_of(hex)
	var entry: Dictionary = tile_training.get(hex, {})
	if entry.is_empty() or entry["owner"] != owner_id:
		var progress := {}
		for t in Balance.TROOP_TYPES:
			progress[t] = randf() * Balance.UNITS[t]["train_turns"]
		entry = {"owner": owner_id, "progress": progress}
		tile_training[hex] = entry
	return entry["progress"]


## The castle a tile's new troops report to: its lord's castle, or your nearest castle.
func troop_castle_for(hex: Vector2i) -> Castle:
	var owner_id := hex_map.owner_of(hex)
	if lords.has(owner_id):
		var lord: Lord = lords[owner_id]
		return lord.castle if lord.castle != null and lord.castle.alive else null
	if owner_id != HexMap.PLAYER:
		return null
	var best: Castle = null
	var best_d := 1 << 30
	for c in player_castles():
		var d := HexCoord.distance(c.hex, hex)
		if d < best_d:
			best_d = d
			best = c
	return best


## One turn of training on every owned tile.
func _tick_land_training() -> void:
	for hex in hex_map.tiles:
		if hex_map.owner_of(hex) != HexMap.NO_OWNER:
			_train_tile(hex, 1.0)


## Under quota, each timer advances and yields a soldier every time it fills.
## At quota it idles at zero, so a loss restarts it from scratch.
func _train_tile(hex: Vector2i, turns: float) -> void:
	var castle := troop_castle_for(hex)
	if castle == null:
		return
	var quota := tile_quota(hex)
	var have := tile_troops(hex)
	var progress := tile_progress(hex)
	var church: bool = improvements.get(hex, "") == "church"
	for t in Balance.TROOP_TYPES:
		var interval: float = Balance.UNITS[t]["train_turns"]
		if have[t] >= quota[t]:
			progress[t] = 0.0
			continue
		# A church speeds lights and heavies; knights keep their pace so they stay rare.
		progress[t] += turns * (Balance.CHURCH_TRAIN_MULT if church and t != Balance.UnitType.KNIGHT else 1.0)
		while progress[t] >= interval and have[t] < quota[t]:
			progress[t] -= interval
			_spawn_friendly(t, castle, hex)
			have[t] += 1
		if have[t] >= quota[t]:
			progress[t] = 0.0


## An owner's troops in the field (x) against the total quota of their land (y).
## x can exceed y: starting troops beyond quota, or land that changed hands.
func troop_totals(owner_id: int) -> Vector2i:
	var quota := 0
	for h in hex_map.tiles_owned_by(owner_id):
		var q := tile_quota(h)
		for t in q:
			quota += q[t]
	return Vector2i(units_of(owner_id).size(), quota)


func player_tile_count() -> int:
	return hex_map.tiles_owned_by(HexMap.PLAYER).size()


func player_tile_cap() -> int:
	var top := 0
	for c in player_castles():
		if c.level >= Balance.CASTLE_MAX_LEVEL:
			top += 1
	if tutorial_running() and tutorial.land_cap > 0:
		return tutorial.land_cap
	return Balance.PLAYER_TILE_CAP + Balance.CAP_PER_EXTRA_CASTLE * maxi(0, player_castles().size() - 1) 		+ Balance.CAP_PER_MAX_CASTLE * top


# --- Cards -------------------------------------------------------------------

## Cards are played in the build phase; "anytime" events during a wave too.
func card_playable_now(card: Card) -> bool:
	if not hoard_choices.is_empty():
		return false
	return phase == Phase.BUILD or (phase == Phase.WAVE and card.playable_anytime())


func select_card(index: int) -> void:
	if index >= deck.hand.size():
		return
	if not card_playable_now(deck.hand[index]):
		# The tile doesn't matter here: this says why the card can't be played at all.
		notify(why_not_card(index, HexMap.HOME))
		return
	# Events that aren't played on a tile take effect as soon as they're clicked.
	if plays_on_click(deck.hand[index]):
		selected_card = -1
		play_card(index, HexMap.HOME)
		return
	selected_card = -1 if selected_card == index else index
	sfx.play_ui("select")
	state_changed.emit()


## Events with no tile to aim at ("any") are played by clicking the card itself.
func plays_on_click(card: Card) -> bool:
	return card.kind == Card.Kind.EVENT and Balance.EVENTS[card.effect_id]["target"] == "any"


func card_valid_at(index: int, hex: Vector2i) -> bool:
	return why_not_card(index, hex) == ""


## Why card `index` can't be played on `hex` ("" if it can).
func why_not_card(index: int, hex: Vector2i) -> String:
	if index < 0 or index >= deck.hand.size():
		return "Pick a card from your hand first."
	var card := deck.hand[index]
	if not hoard_choices.is_empty():
		return "Choose a card from the Ancient Hoard first."
	if phase == Phase.WAVE and not card.playable_anytime():
		return "%s can only be played between waves. During a wave only \"Any time\" events work." % card.title()
	var p := _phase_reason("Cards can be played")
	if p != "" and phase != Phase.WAVE:
		return p
	var gold := _gold_reason(card.play_cost(), "Playing %s" % card.title())
	if gold != "":
		return gold
	match card.kind:
		Card.Kind.LAND:
			return why_not_place(hex)
		Card.Kind.CHARACTER:
			return _why_not_character(hex)
		Card.Kind.EVENT:
			return _why_not_event(card.effect_id, hex)
		Card.Kind.IMPROVEMENT:
			return why_not_improve(card.effect_id, hex)
	return "That card can't be played."


## Why a land card can't go on `hex` ("" if it can).
func why_not_place(hex: Vector2i) -> String:
	if hex_map.is_placed(hex):
		return "That land is already explored. Land cards go on the unexplored hexes around the map."
	if not hex_map.is_in_bounds(hex):
		return "That's beyond the edge of the realm."
	if not hex_map.can_place(hex):
		return "New land must touch explored land. Play it on a hex next to the map."
	return ""


## A character seats a new lord on unowned land, joins a lord as a champion on their
## land, or rides as your champion from your castle.
func _why_not_character(hex: Vector2i) -> String:
	if can_seat_lord(hex) or lord_at(hex) != null or _own_castle_at(hex) != null:
		return ""
	var unexplored := _unexplored_reason(hex)
	if unexplored != "":
		return unexplored
	var where := "Play a character on unowned land to seat a new lord, on a lord's land to give them a champion, or on your castle to make them your champion."
	if not Terrain.is_passable(hex_map.terrain_at(hex)):
		return "No one can be seated on a mountain. " + where
	if hex_map.owner_of(hex) == HexMap.PLAYER:
		return "This is your own land, with no castle on it. " + where
	if improvements.has(hex):
		return "The %s here leaves no room for a lord's castle. %s" % [Balance.IMPROVEMENTS[improvements[hex]]["name"], where]
	return where


func play_card(index: int, hex: Vector2i) -> bool:
	if index < 0 or index >= deck.hand.size():
		return false
	var why := why_not_card(index, hex)
	if why != "":
		notify(why)
		return false
	var card := deck.play(index)
	money -= card.play_cost()
	match card.kind:
		Card.Kind.LAND:
			hex_map.place_tile(hex, card.terrain)
			sfx.play("place", hex_map.hex_center(hex), 0.0)
		Card.Kind.CHARACTER:
			if can_seat_lord(hex):
				_create_lord(card, hex)
			elif lord_at(hex) != null:
				_add_retainer(lord_at(hex), card)
			else:
				_add_player_champion(card, _own_castle_at(hex))
			_character_arrives(card, hex)
		Card.Kind.EVENT:
			_play_event(card.effect_id, hex)
		Card.Kind.IMPROVEMENT:
			_build_improvement(card.effect_id, hex)
	selected_card = -1
	state_changed.emit()
	return true


func can_discard() -> bool:
	return why_not_discard() == ""


func why_not_discard() -> String:
	return _phase_reason("Cards can be discarded")


## Discards a card from your hand, free.
func discard_card(index: int) -> void:
	if index < 0 or index >= deck.hand.size():
		return
	if not can_discard():
		notify(why_not_discard())
		return
	deck.play(index)
	selected_card = -1
	sfx.play_ui("select")
	state_changed.emit()


## In the build phase you take your free cards from the draw pile, then buy more, up to
## your hand limit.
func can_buy_draw() -> bool:
	return why_not_buy_draw() == ""


func why_not_buy_draw() -> String:
	deck.hand_limit = hand_limit()
	var p := _phase_reason("Cards can be drawn")
	if p != "":
		return p
	if deck.hand.size() >= deck.hand_limit:
		return "Your hand is full (%d/%d). Play or discard a card first (select it and press Del)." % [deck.hand.size(), deck.hand_limit]
	if deck.draw_pile.is_empty() and deck.discard_pile.is_empty():
		return "There are no cards left to draw."
	if free_draws > 0:
		return ""
	return _gold_reason(Balance.DRAW_COST, "Drawing a card")


func buy_draw() -> void:
	if not can_buy_draw():
		notify(why_not_buy_draw())
		return
	if free_draws > 0:
		free_draws -= 1
	else:
		money -= Balance.DRAW_COST
	_resolve_calamities(deck.draw(1))
	sfx.play_ui("select")
	state_changed.emit()


# --- Events ------------------------------------------------------------------

func _why_not_event(id: String, hex: Vector2i) -> String:
	var event_name: String = Balance.EVENTS[id]["name"]
	if id == "hoard" and _hoard_pool(null).is_empty():
		return "Your discard pile has nothing the Ancient Hoard could bring back. Play or discard some cards first."
	if Balance.EVENTS[id]["target"] == "open":
		return why_not_place(hex)
	if Balance.EVENTS[id]["target"] == "any":
		return ""
	var unexplored := _unexplored_reason(hex)
	if unexplored != "":
		return unexplored
	match Balance.EVENTS[id]["target"]:
		"lord":
			if lord_at(hex) == null:
				return "%s is played on a vassal's land. Pick a tile one of your lords holds." % event_name
		"owned":
			if hex_map.owner_of(hex) == HexMap.NO_OWNER:
				return "%s is played on owned land, yours or a lord's. Claim this hex first, or pick another." % event_name
			if troop_castle_for(hex) == null:
				return "No castle stands to raise troops from this land. Build a castle first."
		"castle":
			if castle_at(hex) == null:
				return "%s is played on a castle. Pick a castle tile." % event_name
		"level":
			var t: int = Balance.EVENTS[id]["terrain"]
			if hex_map.terrain_at(hex) != t:
				return "%s only works on %s." % [event_name, Terrain.NAMES[t].to_lower()]
			return why_not_level_tile(hex, true)
		"castle_level":
			var c := castle_at(hex)
			if c == null:
				return "%s is played on a castle. Pick a castle tile." % event_name
			return why_not_upgrade(c, true)
	return ""


func _play_event(id: String, hex: Vector2i) -> void:
	_tally("event")
	match id:
		"aid":
			var lord := lord_at(hex)
			var amount := mini(lord.gold, Balance.AID_MAX)
			lord.gold -= amount
			money += amount
			notify("Aid: %s pays you %d gold" % [lord.lord_name, amount])
		"muster":
			_train_tile(hex, Balance.MUSTER_TURNS)
			notify("Muster: the land raises its troops")
		"harvest":
			var plains := 0
			for h in hex_map.tiles_owned_by(HexMap.PLAYER):
				if hex_map.terrain_at(h) == Terrain.Type.PLAINS:
					plains += 1
			money += plains * Balance.HARVEST_PER_PLAINS
			notify("Good Harvest: +%d gold from %d plains" % [plains * Balance.HARVEST_PER_PLAINS, plains])
		"fortify":
			var c := castle_at(hex)
			c.max_hp += Balance.FORTIFY_HP
			c.hp = c.max_hp
			notify("Fortify: the castle is repaired and strengthened")
		"master_mason":
			_raise_castle(castle_at(hex))
			notify("Master Mason: the castle rises a level")
		"scout":
			var found: Array[String] = [Terrain.NAMES[_scout(hex)]]
			var more: Array[Vector2i] = []
			for n in HexCoord.neighbors(hex):
				if hex_map.can_place(n):
					more.append(n)
			if not more.is_empty():
				found.append(Terrain.NAMES[_scout(more.pick_random())])
			notify("Scout: your riders find %s" % " and ".join(found).to_lower())
		"favor":
			var lord := lord_at(hex)
			if phase == Phase.WAVE:
				lord.command_time_left += Balance.FAVOR_SECONDS
				notify("Favor: %ds more command of %s's troops" % [Balance.FAVOR_SECONDS, lord.lord_name])
			else:
				lord.favor_bonus += Balance.FAVOR_SECONDS
				notify("Favor: %ds more command of %s's troops next wave" % [Balance.FAVOR_SECONDS, lord.lord_name])
		"crusade":
			crusade_wave = wave if phase == Phase.WAVE else wave + 1
			notify("Crusade! Every vassal answers your command %s" % ("this wave" if phase == Phase.WAVE else "next wave"))
		"hoard":
			# The hoard card itself was just discarded; it can't come back for itself.
			var pool := _hoard_pool(deck.discard_pile.back())
			pool.shuffle()
			hoard_choices = pool.slice(0, Balance.HOARD_CHOICES)
			notify("Ancient Hoard: choose a card to take back")
		_:
			if Balance.EVENTS[id]["target"] == "level":
				_raise_tile(hex)
				notify("%s: the land rises to level %d" % [Balance.EVENTS[id]["name"], hex_map.level_of(hex)])
	sfx.play_ui("coin")


## Discards that an Ancient Hoard can offer: anything but calamities (and `exclude`).
func _hoard_pool(exclude: Card) -> Array[Card]:
	var pool: Array[Card] = []
	for c in deck.discard_pile:
		if c != exclude and c.kind != Card.Kind.CALAMITY:
			pool.append(c)
	return pool


## Takes the chosen hoard card from the discard pile into your hand.
func take_hoard(card: Card) -> void:
	if not hoard_choices.has(card):
		return
	hoard_choices.clear()
	deck.discard_pile.erase(card)
	deck.hand.append(card)
	sfx.play_ui("coin")
	notify("From the hoard: %s" % card.title())
	state_changed.emit()


## What a character does on arrival, however they're played: some bring land cards
## to your hand, and a pathfinder reveals the nearest unknown land.
func _character_arrives(card: Card, hex: Vector2i) -> void:
	var gifts: Array = Balance.TRAIT_GIFTS.get(card.trait_id, [])
	if not gifts.is_empty():
		for t in gifts:
			var land := Card.land(t)
			land.one_off = true
			deck.hand.append(land)
		notify("%s brings %d %s cards" % [card.character_name, gifts.size(), Terrain.NAMES[gifts[0]].to_lower()])
	if card.trait_id == "pathfinder":
		var found: Array[String] = []
		for h in nearest_unknown(hex, Balance.PATHFINDER_REVEALS):
			found.append(Terrain.NAMES[_scout(h)].to_lower())
		if not found.is_empty():
			notify("%s finds %s" % [card.character_name, " and ".join(found)])


## The `count` unknown hexes nearest `from`: ties go to the one farther from your home
## castle, then clockwise from north (straight up the screen) around `from`.
func nearest_unknown(from: Vector2i, count: int) -> Array[Vector2i]:
	var found: Array[Vector2i] = []
	for h in HexCoord.in_radius(HexMap.HOME, hex_map.map_radius):
		if not hex_map.is_placed(h):
			found.append(h)
	var origin := hex_map.hex_center(from)
	found.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		var da := HexCoord.distance(from, a)
		var db := HexCoord.distance(from, b)
		if da != db:
			return da < db
		var ha := HexCoord.distance(HexMap.HOME, a)
		var hb := HexCoord.distance(HexMap.HOME, b)
		if ha != hb:
			return ha > hb
		return _bearing(origin, hex_map.hex_center(a)) < _bearing(origin, hex_map.hex_center(b)))
	return found.slice(0, count)


## Clockwise angle from north (up the screen, -y) of `to` seen from `from`, in [0, TAU).
static func _bearing(from: Vector2, to: Vector2) -> float:
	var d := to - from
	return fposmod(atan2(d.x, -d.y), TAU)


## Reveals an open hex as random terrain, as likely as the land cards in the deck.
func _scout(hex: Vector2i) -> int:
	var total := 0
	for t in Balance.LAND_CARDS:
		total += Balance.LAND_CARDS[t]
	var roll := randi() % total
	var terrain: int = Balance.LAND_CARDS.keys()[0]
	for t in Balance.LAND_CARDS:
		roll -= Balance.LAND_CARDS[t]
		if roll < 0:
			terrain = t
			break
	hex_map.place_tile(hex, terrain)
	return terrain


# --- Calamities ----------------------------------------------------------------

func _resolve_calamities(cards: Array[Card]) -> void:
	for card in cards:
		_resolve_calamity(card.effect_id)


func _resolve_calamity(id: String) -> void:
	_tally("calamity")
	var title: String = Balance.CALAMITIES[id]["name"]
	var detail := ""
	match id:
		"pay_vassals":
			var paid := 0
			for lord in lords.values():
				var amount := mini(money, Balance.PAY_VASSALS_EACH)
				money -= amount
				lord.gold += amount
				paid += amount
			detail = "you pay %d gold to your lords" % paid if not lords.is_empty() else "you have no vassals to pay"
		"defiance":
			if lords.is_empty():
				detail = "but you have no vassals"
			else:
				var lord: Lord = lords.values().pick_random()
				lord.defiant = true
				detail = "%s will ignore your summons next wave" % lord.lord_name
		"desertion":
			var mine: Array = []
			for u in units_of(HexMap.PLAYER):
				if u.type != Balance.UnitType.CHAMPION:
					mine.append(u)
			mine.shuffle()
			var lost := mini(mine.size(), maxi(1, floori(mine.size() * Balance.DESERTION_SHARE)))
			for i in lost:
				mine[i].die()
			detail = "%d of your troops desert" % lost
	sfx.play_ui("horn")
	notify("Calamity — %s: %s" % [title, detail])


# --- Improvements --------------------------------------------------------------

## Whether `id` can be built on this tile: owned, unimproved, allowed terrain, and the
## owner (you, or the lord from their own gold) can pay.
func can_improve(id: String, hex: Vector2i) -> bool:
	return why_not_improve(id, hex) == ""


func why_not_improve(id: String, hex: Vector2i) -> String:
	var info: Dictionary = Balance.IMPROVEMENTS[id]
	var p := _phase_reason("Improvements can be built")
	if p != "":
		return p
	var unexplored := _unexplored_reason(hex)
	if unexplored != "":
		return unexplored
	if improvements.has(hex):
		return "This tile already has a %s. Each tile holds one improvement." % Balance.IMPROVEMENTS[improvements[hex]]["name"]
	if castle_at(hex) != null:
		return "Improvements can't go on a castle's tile. Pick the land around it."
	var owner_id := hex_map.owner_of(hex)
	if owner_id == HexMap.NO_OWNER:
		return "Improvements go on owned land. Claim this hex, or grant it to a lord, first."
	var t := hex_map.terrain_at(hex)
	var allowed: Array = info["terrain"]
	if allowed.is_empty() and not Terrain.is_passable(t):
		return "Nothing can be built on a mountain."
	if not allowed.is_empty() and not allowed.has(t):
		var names: Array[String] = []
		for a in allowed:
			names.append(Terrain.NAMES[a].to_lower())
		return "A %s can only go on %s." % [info["name"], " or ".join(names)]
	return _gold_reason(info["cost"], "A %s" % info["name"], owner_id)


func _owner_gold(owner_id: int) -> int:
	if owner_id == HexMap.PLAYER:
		return money
	var lord: Lord = lords.get(owner_id)
	return lord.gold if lord != null else 0


func _build_improvement(id: String, hex: Vector2i) -> void:
	_tally("improvement")
	var info: Dictionary = Balance.IMPROVEMENTS[id]
	var owner_id := hex_map.owner_of(hex)
	if owner_id == HexMap.PLAYER:
		money -= info["cost"]
	else:
		(lords[owner_id] as Lord).gold -= info["cost"]
	improvements[hex] = id
	var imp := Improvement.new()
	imp.hex = hex
	imp.id = id
	imp.position = hex_map.improvement_spot(hex)
	imp.ground = hex_map.spot_height(hex, imp.position * View3D.SCALE - hex_map.hex_center(hex) * View3D.SCALE, HexMap.IMPROVEMENT_RADIUS)
	hex_map.improved[hex] = true
	imp.destroyed.connect(_on_improvement_destroyed)
	castle_layer.add_child(imp)
	improvement_nodes[hex] = imp
	deck.hand_limit = hand_limit()
	sfx.play("place", hex_map.hex_center(hex), 0.0)
	notify("%s built (%s pays %d gold)" % [info["name"], owner_name(owner_id), info["cost"]])


## Lords can be seated on any explored, unowned (including fallow), passable tile without a castle.
func can_seat_lord(hex: Vector2i) -> bool:
	return hex_map.is_placed(hex) \
		and hex_map.owner_of(hex) == HexMap.NO_OWNER \
		and Terrain.is_passable(hex_map.terrain_at(hex)) \
		and castle_at(hex) == null and not improvements.has(hex)


func lord_at(hex: Vector2i) -> Lord:
	return lords.get(hex_map.owner_of(hex))


func _create_lord(card: Card, hex: Vector2i) -> Lord:
	var lord := Lord.new()
	lord.id = next_lord_id
	next_lord_id += 1
	lord.lord_name = card.character_name
	lord.trait_id = card.trait_id
	# The lord's banner is their card's colour (the crest's shade of it).
	lord.color = (Balance.TRAIT_COLORS[card.trait_id] as Color).lightened(0.15) if Balance.TRAIT_COLORS.has(card.trait_id) \
		else LORD_COLORS[(lord.id - 1) % LORD_COLORS.size()]
	lord.gold = Balance.LORD_START_GOLD
	lords[lord.id] = lord
	hex_map.owner_colors[lord.id] = lord.color
	hex_map.set_tile_owner(hex, lord.id)
	lord.castle = _create_castle(hex, lord.id, Balance.LORD_CASTLE_HP + lord.castle_hp_bonus(), false)
	# One light and one heavy from the castle itself; they fill the seat tile's quota.
	for t in Balance.LORD_STARTING_TROOPS:
		var fits: bool = tile_troops(hex)[t] < tile_quota(hex)[t]
		_spawn_friendly(t, lord.castle, hex if fits else NO_ORIGIN)
	sfx.play_ui("coin")
	notify("%s is now your vassal" % lord.lord_name)
	return lord


## A retainer joins the lord: their trait applies, and they take the field as a champion.
func _add_retainer(lord: Lord, card: Card) -> void:
	lord.retainers.append(card)
	if card.trait_id == "castellan":
		lord.castle.max_hp += Balance.TRAIT_CASTLE_HP
		lord.castle.hp += Balance.TRAIT_CASTLE_HP
	var champ := _spawn_friendly(Balance.UnitType.CHAMPION, lord.castle, NO_ORIGIN)
	champ.champion_card = card
	champ.letter = card.character_name.substr(0, 1)
	sfx.play_ui("coin")
	notify("%s enters the service of %s and rides as their champion" % [card.character_name, lord.lord_name])


func _own_castle_at(hex: Vector2i) -> Castle:
	var c := castle_at(hex)
	return c if c != null and c.owner_id == HexMap.PLAYER else null


## How many of your own champions carry trait `t`.
func player_trait(t: String) -> int:
	var n := 0
	for r in player_retainers:
		if r.trait_id == t:
			n += 1
	return n


## Seconds of command you get over a lord's troops each wave: their own (lord and
## retainer heralds) plus your heralds.
func vassal_command_duration(lord: Lord) -> float:
	return lord.command_duration() + Balance.TRAIT_COMMAND_BONUS * player_trait("herald")


## Your soldiers' attack multiplier from your captains.
func player_attack_mult() -> float:
	return 1.0 + Balance.TRAIT_ATTACK_BONUS * player_trait("captain")


## A character played on one of your castles serves you: their trait is yours (marshal
## lances on the home tile, castellan HP on the home castle, captains for your troops,
## heralds for your command of every vassal, stewards add gold, bishops raise your tiles' gold), and they ride from that
## castle as your champion.
func _add_player_champion(card: Card, castle: Castle) -> void:
	player_retainers.append(card)
	if card.trait_id == "castellan":
		home_castle.max_hp += Balance.TRAIT_CASTLE_HP
		home_castle.hp += Balance.TRAIT_CASTLE_HP
	var champ := _spawn_friendly(Balance.UnitType.CHAMPION, castle, NO_ORIGIN)
	champ.champion_card = card
	champ.letter = card.character_name.substr(0, 1)
	sfx.play_ui("coin")
	notify("%s rides as your champion (%s)" % [card.character_name, card.trait_id.capitalize()])


func _player_champion_died(card: Card) -> void:
	if phase == Phase.LOST:
		return
	player_retainers.erase(card)
	if card.trait_id == "castellan":
		home_castle.max_hp -= Balance.TRAIT_CASTLE_HP
		home_castle.hp = minf(home_castle.hp, home_castle.max_hp)
	notify("%s, your champion, has fallen — the %s is lost" % [card.character_name, card.trait_id.capitalize()])


## A champion fell: the lord loses that retainer and their trait (unless the lord
## themself is falling, in which case everything goes anyway).
func _champion_died(lord: Lord, card: Card) -> void:
	if lord.castle == null or not lord.castle.alive:
		return
	lord.retainers.erase(card)
	if card.trait_id == "castellan":
		lord.castle.max_hp -= Balance.TRAIT_CASTLE_HP
		lord.castle.hp = minf(lord.castle.hp, lord.castle.max_hp)
	notify("%s, champion of %s, has fallen — the %s is lost" % [
		card.character_name, lord.lord_name, card.trait_id.capitalize()])


# --- Tile & castle actions (build phase) -------------------------------------

func can_claim(hex: Vector2i) -> bool:
	return why_not_claim(hex) == ""


func why_not_claim(hex: Vector2i) -> String:
	var p := _phase_reason("Land can be claimed")
	if p != "":
		return p
	var unexplored := _unexplored_reason(hex)
	if unexplored != "":
		return unexplored
	var o := hex_map.owner_of(hex)
	if o == HexMap.PLAYER:
		return "You already hold this land."
	if o != HexMap.NO_OWNER:
		return "This land belongs to %s. Only unowned land can be claimed." % owner_name(o)
	if player_tile_count() >= player_tile_cap():
		return "You hold %d of %d land, your limit. Build another castle (+%d) or raise one to level %d (+%d) to hold more, or release land you don't need." % [
			player_tile_count(), player_tile_cap(), Balance.CAP_PER_EXTRA_CASTLE,
			Balance.CASTLE_MAX_LEVEL, Balance.CAP_PER_MAX_CASTLE]
	return _gold_reason(Balance.CLAIM_COST, "Claiming land")


func claim(hex: Vector2i) -> void:
	if not can_claim(hex):
		notify(why_not_claim(hex))
		return
	money -= Balance.CLAIM_COST
	hex_map.set_tile_owner(hex, HexMap.PLAYER)
	sfx.play_ui("place")
	state_changed.emit()


func can_release(hex: Vector2i) -> bool:
	return why_not_release(hex) == ""


func why_not_release(hex: Vector2i) -> String:
	var p := _phase_reason("Land can be released")
	if p != "":
		return p
	if hex_map.owner_of(hex) != HexMap.PLAYER:
		return "Only your own land can be released."
	if castle_at(hex) != null:
		return "A castle stands on this land, so it can't be released."
	return _gold_reason(Balance.RELEASE_COST, "Releasing land")


func release(hex: Vector2i) -> void:
	if not can_release(hex):
		notify(why_not_release(hex))
		return
	money -= Balance.RELEASE_COST
	hex_map.set_tile_owner(hex, HexMap.NO_OWNER)
	state_changed.emit()


## Lords whose territory touches this unowned tile.
func grantable_lords(hex: Vector2i) -> Array:
	var out: Array = []
	if not hex_map.is_placed(hex) or hex_map.owner_of(hex) != HexMap.NO_OWNER:
		return out
	for n in HexCoord.neighbors(hex):
		var l := lord_at(n)
		if l != null and not out.has(l):
			out.append(l)
	return out


func can_grant(hex: Vector2i, lord: Lord) -> bool:
	return why_not_grant(hex, lord) == ""


func why_not_grant(hex: Vector2i, lord: Lord) -> String:
	var p := _phase_reason("Land can be granted")
	if p != "":
		return p
	var unexplored := _unexplored_reason(hex)
	if unexplored != "":
		return unexplored
	if hex_map.owner_of(hex) != HexMap.NO_OWNER:
		return "This land already belongs to %s. Only unowned land can be granted." % owner_name(hex_map.owner_of(hex))
	if not grantable_lords(hex).has(lord):
		return "%s's land doesn't touch this hex. Lords can only be granted land next to what they hold." % lord.lord_name
	return _gold_reason(Balance.GRANT_COST, "Granting land")


func grant(hex: Vector2i, lord: Lord) -> void:
	if not can_grant(hex, lord):
		notify(why_not_grant(hex, lord))
		return
	money -= Balance.GRANT_COST
	hex_map.set_tile_owner(hex, lord.id)
	state_changed.emit()


func can_build_castle(hex: Vector2i) -> bool:
	return why_not_build_castle(hex) == ""


func why_not_build_castle(hex: Vector2i) -> String:
	var p := _phase_reason("Castles can be built")
	if p != "":
		return p
	var unexplored := _unexplored_reason(hex)
	if unexplored != "":
		return unexplored
	var o := hex_map.owner_of(hex)
	if o == HexMap.NO_OWNER:
		return "Castles go on your own land. Claim this hex first."
	if o != HexMap.PLAYER:
		return "This land belongs to %s. Castles go on your own land." % owner_name(o)
	if castle_at(hex) != null:
		return "There's already a castle here."
	if not Terrain.is_passable(hex_map.terrain_at(hex)):
		return "Castles can't be built on mountains. Pick open land."
	if improvements.has(hex):
		return "The %s here takes up the land. Castles need a tile without an improvement." % Balance.IMPROVEMENTS[improvements[hex]]["name"]
	return _gold_reason(Balance.CASTLE_BUILD_COST, "A castle")


func build_castle(hex: Vector2i) -> void:
	if not can_build_castle(hex):
		notify(why_not_build_castle(hex))
		return
	money -= Balance.CASTLE_BUILD_COST
	_tally("castle_built")
	_create_castle(hex, HexMap.PLAYER, Balance.CASTLE_HP, false)
	sfx.play_ui("coin")
	state_changed.emit()


## `free`: ignore the gold cost (an upgrade card is paying).
func can_upgrade(c: Castle, free := false) -> bool:
	return why_not_upgrade(c, free) == ""


func why_not_upgrade(c: Castle, free := false) -> String:
	var p := _phase_reason("Castles can be upgraded")
	if p != "":
		return p
	if not c.alive:
		return "That castle has fallen."
	if c.owner_id != HexMap.PLAYER:
		return "That's %s's castle. Lords upgrade their own castles with their gold." % owner_name(c.owner_id)
	if c.level >= Balance.CASTLE_MAX_LEVEL:
		return "This castle is already at the top level (%d)." % Balance.CASTLE_MAX_LEVEL
	return "" if free else _gold_reason(Balance.CASTLE_UPGRADE_COST, "Upgrading the castle")


func upgrade_castle(c: Castle) -> void:
	if not can_upgrade(c):
		notify(why_not_upgrade(c))
		return
	money -= Balance.CASTLE_UPGRADE_COST
	_tally("castle_upgraded")
	_raise_castle(c)
	sfx.play_ui("coin")
	state_changed.emit()


func _raise_castle(c: Castle) -> void:
	c.level += 1
	c.max_hp += Balance.CASTLE_HP_PER_LEVEL
	c.hp += Balance.CASTLE_HP_PER_LEVEL


## Your own land, below max level, without a castle (castle tiles upgrade the castle).
func can_level_tile(hex: Vector2i, free := false) -> bool:
	return why_not_level_tile(hex, free) == ""


func why_not_level_tile(hex: Vector2i, free := false) -> String:
	var p := _phase_reason("Land can be upgraded")
	if p != "":
		return p
	var unexplored := _unexplored_reason(hex)
	if unexplored != "":
		return unexplored
	var o := hex_map.owner_of(hex)
	if o == HexMap.NO_OWNER:
		return "Only your own land can be upgraded. Claim this hex first."
	if o != HexMap.PLAYER:
		return "That's %s's land. Lords upgrade their own land with their gold." % owner_name(o)
	if castle_at(hex) != null:
		return "This tile has a castle. Upgrade the castle instead."
	if hex_map.level_of(hex) >= Balance.TILE_MAX_LEVEL:
		return "This land is fully upgraded (level %d/%d)." % [Balance.TILE_MAX_LEVEL, Balance.TILE_MAX_LEVEL]
	return "" if free else _gold_reason(Balance.TILE_UPGRADE_COST, "Upgrading land")


## Owned land below max level, without a castle (castle tiles upgrade the castle).
func _tile_upgradable(hex: Vector2i) -> bool:
	return hex_map.is_placed(hex) and hex_map.owner_of(hex) != HexMap.NO_OWNER \
		and castle_at(hex) == null and hex_map.level_of(hex) < Balance.TILE_MAX_LEVEL


## Each lord spends their gold above LORD_GOLD_RESERVE: their castle first, then their
## land, lowest level first and the tiles whose levels add the most.
func _lords_invest() -> void:
	var upgrades := 0
	for lord in lords.values():
		var budget: int = lord.gold - Balance.LORD_GOLD_RESERVE
		var c: Castle = lord.castle
		if c != null and c.alive and c.level < Balance.CASTLE_MAX_LEVEL and budget >= Balance.CASTLE_UPGRADE_COST:
			lord.gold -= Balance.CASTLE_UPGRADE_COST
			budget -= Balance.CASTLE_UPGRADE_COST
			_raise_castle(c)
			upgrades += 1
		while budget >= Balance.TILE_UPGRADE_COST:
			var best := Vector2i.ZERO
			var best_score := -INF
			for h in hex_map.tiles_owned_by(lord.id):
				if not _tile_upgradable(h) or improvements.get(h, "") == "reliquary":
					continue
				var score := _level_value(h) - 100.0 * hex_map.level_of(h)
				if score > best_score:
					best_score = score
					best = h
			if best_score == -INF:
				break
			lord.gold -= Balance.TILE_UPGRADE_COST
			budget -= Balance.TILE_UPGRADE_COST
			_raise_tile(best)
			upgrades += 1
	if upgrades > 0:
		notify("Your lords made %d upgrade%s to their land" % [upgrades, "" if upgrades == 1 else "s"])


## How much this tile's next level is worth: troops (heavies and knights count more) and gold.
func _level_value(hex: Vector2i) -> float:
	var t := hex_map.terrain_at(hex)
	var step := Balance.next_level_troops(t, hex_map.level_of(hex))
	return step.get(Balance.UnitType.LIGHT, 0) * 3.0 + step.get(Balance.UnitType.HEAVY, 0) * 5.0 \
		+ step.get(Balance.UnitType.KNIGHT, 0) * 10.0 + Balance.TILE_LEVEL_BONUS[t]["gold"]


func level_tile(hex: Vector2i) -> void:
	if not can_level_tile(hex):
		notify(why_not_level_tile(hex))
		return
	money -= Balance.TILE_UPGRADE_COST
	_tally("land_upgraded")
	_raise_tile(hex)
	sfx.play_ui("coin")
	state_changed.emit()


# --- Why not -----------------------------------------------------------------
# Every refusal says what's in the way and how to get past it. Each why_not_* returns
# "" when the action is allowed; its can_* is just a test for "".

## Build-phase-only actions: `action` reads like "Land can be claimed".
func _phase_reason(action: String) -> String:
	match phase:
		Phase.BUILD:
			return ""
		Phase.WAVE:
			return "%s only between waves. Wait for this wave to end." % action
	return "The game is over. Start a new game from the menu (Esc)."


## "" if `payer` (you or a lord) can afford `cost`; else what it costs and what they have.
func _gold_reason(cost: int, what: String, payer: int = HexMap.PLAYER) -> String:
	var have := _owner_gold(payer)
	if have >= cost:
		return ""
	if payer == HexMap.PLAYER:
		return "%s costs %d gold and you have %d. You earn gold from your land at the start of each build phase." % [what, cost, have]
	return "%s costs %d gold and %s has %d. Lords earn gold from their land each build phase." % [what, cost, owner_name(payer), have]


func _unexplored_reason(hex: Vector2i) -> String:
	if hex_map.is_placed(hex):
		return ""
	return "That hex is unexplored. Play a land card on it first."


func _raise_tile(hex: Vector2i) -> void:
	hex_map.levels[hex] = hex_map.level_of(hex) + 1


func _on_improvement_destroyed(imp: Improvement) -> void:
	improvements.erase(imp.hex)
	improvement_nodes.erase(imp.hex)
	hex_map.improved.erase(imp.hex)
	spawn_fx(Fx.Kind.PUFF, imp.position, Color("e8dcc0"))
	sfx.play("fall", imp.position, 0.0)
	notify("The enemy has destroyed a %s" % Balance.IMPROVEMENTS[imp.id]["name"])
	imp.queue_free()
	deck.hand_limit = hand_limit()
	state_changed.emit()


# --- Selection & orders ------------------------------------------------------

func _unhandled_input(event: InputEvent) -> void:
	if not is_running():
		return
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				_mouse_down = true
				_dragging = false
				_double_click = mb.double_click
				_drag_start = mb.position
			elif _mouse_down:
				_mouse_down = false
				if _dragging:
					_dragging = false
					_box_select(Rect2(_drag_start, mb.position - _drag_start).abs())
					hud.set_drag_rect(Rect2())
				elif _double_click and selected_card < 0 and _friendly_at(mb.position) != null:
					select_same_kind(_friendly_at(mb.position))
				else:
					_left_click(mb.position)
		elif mb.button_index == MOUSE_BUTTON_RIGHT and mb.pressed:
			var world := camera.ground_point(mb.position)
			if world != Vector2.INF:
				_right_click(world)
	elif event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		if _mouse_down and not _dragging and mm.position.distance_to(_drag_start) > 8.0:
			_dragging = true
		if _dragging:
			hud.set_drag_rect(Rect2(_drag_start, mm.position - _drag_start).abs())
	elif event is InputEventKey and event.is_pressed() and not event.is_echo():
		var key := (event as InputEventKey).keycode
		if key == KEY_ESCAPE:
			selected_card = -1
			_set_selected_units([])
			_select_hex(Vector2i.ZERO, false)
		elif key == KEY_SPACE:
			start_wave()
		elif key == KEY_X:
			clear_selected_orders()
		elif STANCE_KEYS.has(key):
			set_selected_stance(STANCE_KEYS[key])
		elif (key == KEY_DELETE or key == KEY_BACKSPACE) and selected_card >= 0:
			discard_card(selected_card)
		elif key == KEY_C:
			buy_draw()
		elif key == KEY_M:
			notify("Sound off" if sfx.toggle_mute() else "Sound on")
		elif key == KEY_F1:
			hud.toggle_debug()
		elif key == KEY_F2:
			set_debug_infinite_gold(not debug_infinite_gold)
		elif key == KEY_F3:
			set_debug_infinite_build(not debug_infinite_build)
		elif key >= KEY_1 and key <= KEY_9:
			select_card(key - KEY_1)


func _left_click(screen: Vector2) -> void:
	var world := camera.ground_point(screen)
	if world == Vector2.INF:
		return
	var hex := hex_map.hex_at(world)
	if selected_card >= 0:
		play_card(selected_card, hex)
		return
	var u := _friendly_at(screen)
	if u != null:
		_set_selected_units([u])
		return
	_set_selected_units([])
	_select_hex(hex, hex_map.is_placed(hex))


func _right_click(world: Vector2) -> void:
	if selected_card >= 0:
		selected_card = -1
		state_changed.emit()
		return
	if selected_units.is_empty():
		return
	var c := castle_at(hex_map.hex_at(world))
	if c != null and c.owner_id == HexMap.PLAYER:
		var moved := 0
		for u in selected_units:
			if u.owner_id == HexMap.PLAYER:
				u.reassign(c, idle_slot(c))
				moved += 1
		if moved > 0:
			notify("%d troops stationed at this castle" % moved)
			return
	if phase == Phase.BUILD:
		_post_selected(world)
		return
	if phase != Phase.WAVE:
		return
	var dest := why_not_destination(hex_map.hex_at(world))
	if dest != "":
		notify(dest)
		return
	var refused := 0
	for u in selected_units:
		if u.owner_id > 0:
			var lord: Lord = lords.get(u.owner_id)
			if lord == null or (lord.command_time_left <= 0.0 and not crusading()):
				refused += 1
				continue
			_tally("vassal_order")
		u.give_order(world)
	if refused > 0:
		notify("%d vassal troop%s ignored you: your command time with their lord has run out. Play Favor for more time, or Crusade to command every vassal this wave." % [
			refused, "" if refused == 1 else "s"])


## Why troops can't be sent to `hex` ("" if they can): only explored, open ground.
func why_not_destination(hex: Vector2i) -> String:
	if not hex_map.is_placed(hex):
		return "Troops only go where you've explored. Play a land card there first."
	if not hex_map.is_passable_hex(hex):
		return "Troops can't stand on mountains. Pick open ground."
	return ""


## Build phase: send the selected troops to wait at a spot, in a loose cluster. Vassal
## troops can only be posted on their own lord's land. Posts last until you station
## the troops at a castle or clear them (X).
func _post_selected(world: Vector2) -> void:
	var hex := hex_map.hex_at(world)
	var dest := why_not_destination(hex)
	if dest != "":
		notify(dest)
		return
	var posted := 0
	var refused := 0
	var slot := 0
	for u in selected_units:
		if u.owner_id != HexMap.PLAYER and hex_map.owner_of(hex) != u.owner_id:
			refused += 1
			continue
		# A loose cluster around the click, skipping spots on mountains.
		var spot := world
		for tries in 64:
			var p := world + Vector2.RIGHT.rotated(slot * 2.4) * sqrt(slot) * 9.0
			slot += 1
			if hex_map.is_passable_at(p, true):
				spot = p
				break
		u.post = spot
		u.clear_order()
		posted += 1
	if posted > 0:
		_tally("post")
		notify("%d troops posted" % posted)
	if refused > 0:
		notify("%d vassal troop%s stayed put: vassals can only be posted on their own lord's land." % [
			refused, "" if refused == 1 else "s"])


## Hotkeys for the stances of the selected troops.
const STANCE_KEYS := {
	KEY_Q: Unit.Stance.AGGRESSIVE, KEY_E: Unit.Stance.DEFENSIVE,
	KEY_R: Unit.Stance.STAND_GROUND, KEY_T: Unit.Stance.NO_ATTACK,
}


## Sets the stance of your own selected troops (vassal troops fight their lord's way).
func set_selected_stance(stance: int) -> void:
	if selected_units.is_empty():
		notify("Select some of your troops first: click one, or drag a box around several.")
		return
	var changed := 0
	var vassal := 0
	for u in selected_units:
		if u.owner_id == HexMap.PLAYER:
			u.stance = stance
			u.target = null
			changed += 1
		else:
			vassal += 1
	if changed > 0:
		_tally("stance")
		notify("%d troop%s: %s" % [changed, "" if changed == 1 else "s", Unit.STANCE_NAMES[stance]])
	if vassal > 0:
		notify("%d vassal troop%s kept their stance: vassals fight their lord's way. Stances are for your own troops." % [
			vassal, "" if vassal == 1 else "s"])
	state_changed.emit()


func clear_selected_orders() -> void:
	for u in selected_units:
		u.clear_order()
		if phase == Phase.BUILD:
			u.post = Vector2.INF


## Soldiers are picked on screen, by the middle of their body (they stand up off the map).
const PICK_HEIGHT := 0.25
const PICK_RADIUS_PX := 18.0


func _friendly_at(screen: Vector2) -> Unit:
	var best: Unit = null
	var best_d := PICK_RADIUS_PX
	for u in units:
		var h := _pick_height(u)
		if u.side != Unit.Side.FRIENDLY or not u.alive or not camera.is_visible_point(u.position, h):
			continue
		var d := camera.screen_point(u.position, h).distance_to(screen)
		if d <= best_d:
			best_d = d
			best = u
	return best


func _pick_height(u: Unit) -> float:
	return PICK_HEIGHT + (0.0 if is_nan(u.ground_y) else u.ground_y)


## Double-click: every soldier on screen of the same type and owner as `u`.
func select_same_kind(u: Unit) -> void:
	var picked: Array[Unit] = []
	for o in units:
		if o.side == Unit.Side.FRIENDLY and o.alive and o.type == u.type and o.owner_id == u.owner_id \
				and (o == u or camera.is_visible_point(o.position, _pick_height(o))):
			picked.append(o)
	_set_selected_units(picked)


func _box_select(screen_rect: Rect2) -> void:
	var picked: Array[Unit] = []
	for u in units:
		if u.side == Unit.Side.FRIENDLY and u.alive and camera.is_visible_point(u.position, _pick_height(u)) \
				and screen_rect.has_point(camera.screen_point(u.position, _pick_height(u))):
			picked.append(u)
	_set_selected_units(picked)


func _set_selected_units(list: Array) -> void:
	for u in selected_units:
		if is_instance_valid(u):
			u.selected = false
	selected_units.assign(list)
	for u in selected_units:
		u.selected = true
	if not list.is_empty():
		_select_hex(Vector2i.ZERO, false)
	state_changed.emit()


func _select_hex(hex: Vector2i, on: bool) -> void:
	selected_hex = hex
	has_selected_hex = on
	hex_map.set_selected(hex, on)
	state_changed.emit()


func _update_hover() -> void:
	hover_reason = ""
	var world := camera.ground_point(get_viewport().get_mouse_position())
	var h := hex_map.hex_at(world) if world != Vector2.INF else Vector2i(9999, 9999)
	var state: int = HexMap.Hover.NONE
	if world != Vector2.INF and hex_map.is_in_bounds(h):
		if selected_card >= 0:
			hover_reason = why_not_card(selected_card, h)
			state = HexMap.Hover.VALID if hover_reason == "" else HexMap.Hover.INVALID
		else:
			state = HexMap.Hover.NEUTRAL
	hex_map.set_hover(h, state)


## Shows a message; messages arriving while one is still up stack (last three kept).
func notify(text: String) -> void:
	if message_time_left > 0.0 and message != "":
		var lines := message.split("\n")
		lines.append(text)
		message = "\n".join(lines.slice(maxi(0, lines.size() - 3)))
	else:
		message = text
	message_time_left = 5.0


# --- Debug -------------------------------------------------------------------

func debug_spawn(dir_name: String, type: int, count: int) -> void:
	var edges := Waves.edge_hexes(dir_name, hex_map)
	if edges.is_empty():
		return
	for i in count:
		spawn_enemy(type, Waves.spawn_point(edges, hex_map))


func set_debug_infinite_gold(on: bool) -> void:
	if on == debug_infinite_gold:
		return
	debug_infinite_gold = on
	if on:
		_gold_before_debug = money
		money = DEBUG_GOLD
	else:
		money = _gold_before_debug
	notify("Debug: unlimited gold %s" % ("on" if on else "off"))
	state_changed.emit()


func set_debug_infinite_build(on: bool) -> void:
	if on == debug_infinite_build:
		return
	debug_infinite_build = on
	if on:
		build_time_left = Balance.BUILD_PHASE_SECONDS
	notify("Debug: unlimited build time %s" % ("on" if on else "off"))
	state_changed.emit()


func debug_add_gold() -> void:
	money += 200
	state_changed.emit()


## Fills radius 3 with mixed terrain, claims the inner ring, seats a test lord, and
## trains every owned tile up to quota.
func debug_test_layout() -> void:
	var pattern := [
		Terrain.Type.PLAINS, Terrain.Type.WOODS, Terrain.Type.HILLS, Terrain.Type.PLAINS,
		Terrain.Type.WOODS, Terrain.Type.PLAINS, Terrain.Type.HILLS, Terrain.Type.MOUNTAINS,
	]
	var i := 0
	for h in HexCoord.in_radius(HexMap.HOME, 3):
		if not hex_map.is_placed(h):
			hex_map.place_tile(h, pattern[i % pattern.size()])
			i += 1
	for h in HexCoord.neighbors(HexMap.HOME):
		if hex_map.owner_of(h) == HexMap.NO_OWNER and player_tile_count() < player_tile_cap():
			hex_map.set_tile_owner(h, HexMap.PLAYER)
	for h in HexCoord.in_radius(HexMap.HOME, 3):
		if HexCoord.distance(HexMap.HOME, h) == 3 and can_seat_lord(h):
			var lord := _create_lord(Card.character("Testwick", "captain"), h)
			for n in HexCoord.neighbors(h):
				if hex_map.is_placed(n) and hex_map.owner_of(n) == HexMap.NO_OWNER:
					hex_map.set_tile_owner(n, lord.id)
			break
	# Fill every owned tile's quota so the layout is ready to fight.
	for h in hex_map.tiles:
		if hex_map.owner_of(h) != HexMap.NO_OWNER:
			_train_tile(h, 3.0)
	money += 200
	state_changed.emit()
