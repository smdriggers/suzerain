class_name Game
extends Node2D
## Main controller: phases, economy, cards, lords, castles, selection and orders.

signal state_changed

enum Phase { BUILD, WAVE, WON, LOST }

const PLAYER_COLOR := Color("4a7fd4")
const LORD_COLORS: Array[Color] = [
	Color("9b59b6"), Color("1abc9c"), Color("e67e22"),
	Color("e84393"), Color("f1c40f"), Color("8d6e63"),
]

@onready var hex_map: HexMap = $HexMap
@onready var castle_layer: Node2D = $Castles
@onready var unit_layer: Node2D = $Units
@onready var hud: Hud = $HUD

var phase: int = Phase.BUILD
var wave := 0
var build_time_left := 0.0
var money := 0
var deck := Deck.new()
## lord id -> Lord
var lords: Dictionary = {}
var castles: Array[Castle] = []
var units: Array[Unit] = []
var home_castle: Castle
var next_lord_id := 1

var selected_card := -1
var selected_hex := Vector2i.ZERO
var has_selected_hex := false
var selected_units: Array[Unit] = []
var debug_overlay := false
var sfx: Sfx
var _fx_layer: Node2D

var message := ""
var message_time_left := 0.0

var _spawn_queue: Array = []
var _spawn_timer := 0.0
var _mouse_down := false
var _dragging := false
var _drag_start := Vector2.ZERO


func _ready() -> void:
	sfx = Sfx.new()
	add_child(sfx)
	_fx_layer = Node2D.new()
	add_child(_fx_layer)
	hex_map.owner_colors[HexMap.PLAYER] = PLAYER_COLOR
	hex_map.place_tile(HexMap.HOME, Terrain.Type.PLAINS, HexMap.PLAYER)
	home_castle = _create_castle(HexMap.HOME, HexMap.PLAYER, Balance.HOME_CASTLE_HP, true)
	for t in Balance.STARTING_TROOPS:
		_spawn_friendly(t, home_castle)
	money = Balance.START_MONEY
	deck.draw(Balance.STARTING_HAND)
	hud.setup(self)
	_begin_build_phase(true)


func _process(delta: float) -> void:
	message_time_left -= delta
	_update_hover()
	match phase:
		Phase.BUILD:
			build_time_left -= delta
			if build_time_left <= 0.0:
				start_wave()
		Phase.WAVE:
			_spawn_timer -= delta
			while _spawn_timer <= 0.0 and not _spawn_queue.is_empty():
				var entry: Dictionary = _spawn_queue.pop_front()
				spawn_enemy(entry["type"], entry["pos"])
				_spawn_timer += Balance.SPAWN_INTERVAL
			_tick_vassal_command(delta)
			if _spawn_queue.is_empty() and enemies().is_empty():
				_end_wave()


func spawn_fx(kind: int, pos: Vector2, color: Color) -> void:
	var fx := Fx.new()
	fx.kind = kind
	fx.color = color
	fx.position = pos
	if kind == Fx.Kind.RING:
		fx.life = 0.9
	_fx_layer.add_child(fx)


func is_running() -> bool:
	return phase == Phase.BUILD or phase == Phase.WAVE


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
		_tick_training()
		for u in units:
			if u.side == Unit.Side.FRIENDLY:
				u.hp = u.max_hp
		for c in castles:
			c.repair(Balance.CASTLE_REPAIR_PER_PHASE)
		deck.draw(Balance.DRAWS_PER_PHASE)
	for lord in lords.values():
		_lord_recruit(lord)
	notify("Build phase â€” wave %d is coming" % (wave + 1))
	state_changed.emit()


func start_wave() -> void:
	if phase != Phase.BUILD:
		return
	wave += 1
	phase = Phase.WAVE
	selected_card = -1
	_spawn_queue = Waves.build_spawn_queue(wave, hex_map)
	_spawn_timer = 0.0
	for lord in lords.values():
		lord.command_time_left = lord.command_duration()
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


func _spawn_friendly(type: int, castle: Castle) -> Unit:
	var u := Unit.new()
	u.setup(self, Unit.Side.FRIENDLY, type, castle.owner_id, castle, owner_color(castle.owner_id))
	u.idle_offset = _idle_slot(castle)
	u.position = castle.position + u.idle_offset
	unit_layer.add_child(u)
	units.append(u)
	return u


func spawn_enemy(type: int, pos: Vector2) -> Unit:
	var u := Unit.new()
	u.setup(self, Unit.Side.ENEMY, type, -1, null, Unit.ENEMY_COLOR)
	u.position = pos
	unit_layer.add_child(u)
	units.append(u)
	return u


func _idle_slot(castle: Castle) -> Vector2:
	var i := units_at(castle).size()
	var ring := int(i / 8.0)
	return Vector2.RIGHT.rotated(i * TAU / 8.0 + ring * 0.4) * (24.0 + ring * 14.0)


func on_unit_died(u: Unit) -> void:
	units.erase(u)
	if selected_units.has(u):
		selected_units.erase(u)
		state_changed.emit()


func _tick_vassal_command(delta: float) -> void:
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
	var c := Castle.new()
	c.game = self
	c.hex = hex
	c.owner_id = owner_id
	c.is_home = home
	c.max_hp = hp
	c.hp = hp
	c.color = owner_color(owner_id)
	c.position = hex_map.hex_center(hex)
	c.fallen.connect(_on_castle_fallen)
	castle_layer.add_child(c)
	castles.append(c)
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
func nearest_reachable_castle(pos: Vector2) -> Castle:
	var list: Array = []
	for c in castles:
		if c.alive:
			list.append(c)
	list.sort_custom(func(a, b): return a.position.distance_squared_to(pos) < b.position.distance_squared_to(pos))
	for c in list:
		if not hex_map.find_path(pos, c.position).is_empty():
			return c
	return null


func player_castles() -> Array:
	var out: Array = []
	for c in castles:
		if c.alive and c.owner_id == HexMap.PLAYER:
			out.append(c)
	return out


func _on_castle_fallen(c: Castle) -> void:
	castles.erase(c)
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
		notify("Lord %s has fallen. Their land lies fallow." % lord.lord_name)
	else:
		for u in units_at(c):
			u.reassign(home_castle, _idle_slot(home_castle))
		notify("One of your castles has fallen")
	c.queue_free()
	state_changed.emit()


func _tick_training() -> void:
	for c in castles:
		for entry in c.training.duplicate():
			entry["phases_left"] -= 1
			if entry["phases_left"] <= 0:
				c.training.erase(entry)
				_spawn_friendly(entry["type"], c)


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
		return "Lord " + (lords[owner_id] as Lord).lord_name
	return "Unowned"


func income(owner_id: int) -> int:
	var total := 0
	for h in hex_map.tiles_owned_by(owner_id):
		total += Balance.TERRAIN_MONEY[hex_map.terrain_at(h)]
	if lords.has(owner_id):
		total += (lords[owner_id] as Lord).income_bonus()
	return total


func support_cap(owner_id: int) -> int:
	var total := 0
	for h in hex_map.tiles_owned_by(owner_id):
		total += Balance.TERRAIN_SUPPORT[hex_map.terrain_at(h)]
	for c in castles:
		if c.alive and c.owner_id == owner_id:
			total += (c.level - 1) * Balance.CASTLE_SUPPORT_PER_LEVEL
	if lords.has(owner_id):
		total += (lords[owner_id] as Lord).support_bonus()
	return total


func support_used(owner_id: int) -> int:
	var total := 0
	for u in units_of(owner_id):
		total += u.support()
	for c in castles:
		if c.owner_id == owner_id:
			for entry in c.training:
				total += Balance.UNITS[entry["type"]]["support"]
	return total


func player_tile_count() -> int:
	return hex_map.tiles_owned_by(HexMap.PLAYER).size()


func player_tile_cap() -> int:
	return Balance.PLAYER_TILE_CAP + Balance.CAP_PER_EXTRA_CASTLE * maxi(0, player_castles().size() - 1)


# --- Cards -------------------------------------------------------------------

func select_card(index: int) -> void:
	if phase != Phase.BUILD or index >= deck.hand.size():
		return
	selected_card = -1 if selected_card == index else index
	sfx.play_ui("select")
	state_changed.emit()


func card_valid_at(index: int, hex: Vector2i) -> bool:
	if index < 0 or index >= deck.hand.size():
		return false
	var card := deck.hand[index]
	if card.kind == Card.Kind.LAND:
		return hex_map.can_place(hex)
	return can_seat_lord(hex) or lord_at(hex) != null


func play_card(index: int, hex: Vector2i) -> bool:
	if phase != Phase.BUILD:
		notify("Cards can only be played during the build phase")
		return false
	if not card_valid_at(index, hex):
		notify("Can't play that card there")
		return false
	var card := deck.play(index)
	if card.kind == Card.Kind.LAND:
		hex_map.place_tile(hex, card.terrain)
		sfx.play("place", hex_map.hex_center(hex), 0.0)
	elif can_seat_lord(hex):
		_create_lord(card, hex)
	else:
		_add_retainer(lord_at(hex), card)
	selected_card = -1
	state_changed.emit()
	return true


## Lords can be seated on any explored, unowned (including fallow), passable tile without a castle.
func can_seat_lord(hex: Vector2i) -> bool:
	return hex_map.is_placed(hex) \
		and hex_map.owner_of(hex) == HexMap.NO_OWNER \
		and Terrain.is_passable(hex_map.terrain_at(hex)) \
		and castle_at(hex) == null


func lord_at(hex: Vector2i) -> Lord:
	return lords.get(hex_map.owner_of(hex))


func _create_lord(card: Card, hex: Vector2i) -> Lord:
	var lord := Lord.new()
	lord.id = next_lord_id
	next_lord_id += 1
	lord.lord_name = card.character_name
	lord.trait_id = card.trait_id
	lord.color = LORD_COLORS[(lord.id - 1) % LORD_COLORS.size()]
	lord.gold = Balance.LORD_START_GOLD
	lords[lord.id] = lord
	hex_map.owner_colors[lord.id] = lord.color
	hex_map.set_tile_owner(hex, lord.id)
	lord.castle = _create_castle(hex, lord.id, Balance.LORD_CASTLE_HP + lord.castle_hp_bonus(), false)
	_lord_recruit(lord)
	sfx.play_ui("coin")
	notify("%s is now your vassal" % lord.lord_name)
	return lord


func _add_retainer(lord: Lord, card: Card) -> void:
	lord.retainers.append(card)
	if card.trait_id == "castellan":
		lord.castle.max_hp += Balance.TRAIT_CASTLE_HP
		lord.castle.hp += Balance.TRAIT_CASTLE_HP
		lord.castle.queue_redraw()
	_lord_recruit(lord)
	sfx.play_ui("coin")
	notify("%s enters the service of %s" % [card.character_name, lord.lord_name])


## Lords spend their own gold on troops, drifting toward their troop ratio, up to their
## support cap. They buy whichever type they're most short of; if that type doesn't fit
## their remaining support they take the next-most-needed that does; if they can't
## afford it, they save their gold for next phase.
func _lord_recruit(lord: Lord) -> void:
	if lord.castle == null or not lord.castle.alive:
		return
	while true:
		var counts := _lord_troop_counts(lord)
		var headroom := support_cap(lord.id) - support_used(lord.id)
		var t := -1
		for candidate in Game.types_by_need(counts, lord.troop_ratio):
			if Balance.UNITS[candidate]["support"] <= headroom:
				t = candidate
				break
		if t < 0 or lord.gold < Balance.UNITS[t]["cost"]:
			return
		lord.gold -= Balance.UNITS[t]["cost"]
		_queue_or_spawn(t, lord.castle)


## The lord's troops by type, counting knights still in training.
func _lord_troop_counts(lord: Lord) -> Dictionary:
	var counts := {}
	for t in lord.troop_ratio:
		counts[t] = 0
	for u in units_of(lord.id):
		counts[u.type] = counts.get(u.type, 0) + 1
	for entry in lord.castle.training:
		counts[entry["type"]] = counts.get(entry["type"], 0) + 1
	return counts


## Unit types ordered from most to least needed to move `counts` toward `ratio`
## (largest shortfall against the ratio's share of one more unit comes first).
static func types_by_need(counts: Dictionary, ratio: Dictionary) -> Array:
	var weight_total := 0.0
	var unit_total := 1
	for t in ratio:
		weight_total += ratio[t]
		unit_total += counts.get(t, 0)
	var types: Array = ratio.keys()
	types.sort_custom(func(a, b):
		var need_a: float = ratio[a] / weight_total * unit_total - counts.get(a, 0)
		var need_b: float = ratio[b] / weight_total * unit_total - counts.get(b, 0)
		return need_a > need_b)
	return types


func _queue_or_spawn(t: int, castle: Castle) -> void:
	var phases: int = Balance.UNITS[t]["train_phases"]
	if phases > 0:
		castle.training.append({"type": t, "phases_left": phases})
	else:
		_spawn_friendly(t, castle)


# --- Tile & castle actions (build phase) -------------------------------------

func can_claim(hex: Vector2i) -> bool:
	return phase == Phase.BUILD and hex_map.is_placed(hex) \
		and hex_map.owner_of(hex) == HexMap.NO_OWNER \
		and player_tile_count() < player_tile_cap()


func claim(hex: Vector2i) -> void:
	if can_claim(hex):
		hex_map.set_tile_owner(hex, HexMap.PLAYER)
		sfx.play_ui("place")
		state_changed.emit()


func can_release(hex: Vector2i) -> bool:
	return phase == Phase.BUILD and hex_map.owner_of(hex) == HexMap.PLAYER and castle_at(hex) == null


func release(hex: Vector2i) -> void:
	if can_release(hex):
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


func grant(hex: Vector2i, lord: Lord) -> void:
	if phase != Phase.BUILD or not grantable_lords(hex).has(lord):
		return
	hex_map.set_tile_owner(hex, lord.id)
	_lord_recruit(lord)
	state_changed.emit()


func can_build_castle(hex: Vector2i) -> bool:
	return phase == Phase.BUILD and hex_map.owner_of(hex) == HexMap.PLAYER \
		and castle_at(hex) == null and Terrain.is_passable(hex_map.terrain_at(hex)) \
		and money >= Balance.CASTLE_BUILD_COST


func build_castle(hex: Vector2i) -> void:
	if can_build_castle(hex):
		money -= Balance.CASTLE_BUILD_COST
		_create_castle(hex, HexMap.PLAYER, Balance.CASTLE_HP, false)
		sfx.play_ui("coin")
		state_changed.emit()


func can_upgrade(c: Castle) -> bool:
	return phase == Phase.BUILD and c.alive and c.owner_id == HexMap.PLAYER \
		and c.level < Balance.CASTLE_MAX_LEVEL and money >= Balance.CASTLE_UPGRADE_COST


func upgrade_castle(c: Castle) -> void:
	if can_upgrade(c):
		money -= Balance.CASTLE_UPGRADE_COST
		c.level += 1
		c.max_hp += Balance.CASTLE_HP_PER_LEVEL
		c.hp += Balance.CASTLE_HP_PER_LEVEL
		c.queue_redraw()
		sfx.play_ui("coin")
		state_changed.emit()


func can_recruit(c: Castle, t: int) -> bool:
	var stats: Dictionary = Balance.UNITS[t]
	return phase == Phase.BUILD and c.alive and c.owner_id == HexMap.PLAYER \
		and money >= stats["cost"] \
		and support_used(HexMap.PLAYER) + stats["support"] <= support_cap(HexMap.PLAYER)


func recruit(c: Castle, t: int) -> void:
	if can_recruit(c, t):
		money -= Balance.UNITS[t]["cost"]
		_queue_or_spawn(t, c)
		sfx.play_ui("coin")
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
				_drag_start = mb.position
			elif _mouse_down:
				_mouse_down = false
				if _dragging:
					_dragging = false
					_box_select(Rect2(_drag_start, mb.position - _drag_start).abs())
					hud.set_drag_rect(Rect2())
				else:
					_left_click(get_global_mouse_position())
		elif mb.button_index == MOUSE_BUTTON_RIGHT and mb.pressed:
			_right_click(get_global_mouse_position())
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
		elif key == KEY_M:
			notify("Sound off" if sfx.toggle_mute() else "Sound on")
		elif key == KEY_F1:
			hud.toggle_debug()
		elif key >= KEY_1 and key <= KEY_9:
			select_card(key - KEY_1)


func _left_click(world: Vector2) -> void:
	var hex := hex_map.hex_at(world)
	if selected_card >= 0:
		play_card(selected_card, hex)
		return
	var u := _friendly_at(world)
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
				u.reassign(c, _idle_slot(c))
				moved += 1
		if moved > 0:
			notify("%d troops stationed at this castle" % moved)
			return
	if phase != Phase.WAVE:
		notify("Orders can only be given during a wave")
		return
	var refused := false
	for u in selected_units:
		if u.owner_id > 0:
			var lord: Lord = lords.get(u.owner_id)
			if lord == null or lord.command_time_left <= 0.0:
				refused = true
				continue
		u.give_order(world)
	if refused:
		notify("Some vassal troops have no command time left")


func clear_selected_orders() -> void:
	for u in selected_units:
		u.clear_order()


func _friendly_at(world: Vector2) -> Unit:
	var best: Unit = null
	var best_d := Balance.UNIT_RADIUS + 4.0
	for u in units:
		if u.side == Unit.Side.FRIENDLY and u.alive and u.position.distance_to(world) <= best_d:
			best_d = u.position.distance_to(world)
			best = u
	return best


func _box_select(screen_rect: Rect2) -> void:
	var inv := get_viewport().get_canvas_transform().affine_inverse()
	var a := inv * screen_rect.position
	var b := inv * screen_rect.end
	var world := Rect2(a, b - a).abs()
	var picked: Array[Unit] = []
	for u in units:
		if u.side == Unit.Side.FRIENDLY and u.alive and world.has_point(u.position):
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
	var h := hex_map.hex_at(get_global_mouse_position())
	var state: int = HexMap.Hover.NONE
	if hex_map.is_in_bounds(h):
		if selected_card >= 0:
			state = HexMap.Hover.VALID if card_valid_at(selected_card, h) else HexMap.Hover.INVALID
		else:
			state = HexMap.Hover.NEUTRAL
	hex_map.set_hover(h, state)


func notify(text: String) -> void:
	message = text
	message_time_left = 4.0


# --- Debug -------------------------------------------------------------------

func debug_spawn(dir_name: String, type: int, count: int) -> void:
	var edges := Waves.edge_hexes(dir_name, hex_map)
	if edges.is_empty():
		return
	for i in count:
		spawn_enemy(type, Waves.spawn_point(edges, hex_map))


func debug_add_gold() -> void:
	money += 200
	state_changed.emit()


## Fills radius 3 with mixed terrain, claims the inner ring, and seats a test lord.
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
			var lord := _create_lord(Card.character("Testwick", "champion"), h)
			for n in HexCoord.neighbors(h):
				if hex_map.is_placed(n) and hex_map.owner_of(n) == HexMap.NO_OWNER:
					hex_map.set_tile_owner(n, lord.id)
			lord.gold += 100
			_lord_recruit(lord)
			break
	money += 200
	state_changed.emit()
