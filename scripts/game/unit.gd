class_name Unit
extends Node2D
## A single soldier. Moves fluidly; uses the hex graph only to route around mountains.
##
## Targeting rule: attack the nearest enemy reachable without passing through another
## soldier. Stick with it until it dies or the path is cut off, then pick the next.
## Under a direct order, "nearest" is measured from the order point.

enum Side { FRIENDLY, ENEMY }
## How your own troops fight (decided Dec 4). Vassal troops always fight their lord's
## way (AGGRESSIVE, leashed to the lord's land).
##   AGGRESSIVE: answer any spotted enemy within RESPONSE_RADIUS hexes of the post or castle.
##   DEFENSIVE: only within DEFENSIVE_LEASH_HEXES of the post or castle, then go back.
##   STAND_GROUND: never move on their own; fight only what comes into reach.
##   NO_ATTACK: never fight, even when hit; for pulling troops back.
enum Stance { AGGRESSIVE, DEFENSIVE, STAND_GROUND, NO_ATTACK }
const STANCE_NAMES := ["Aggressive", "Defensive", "Stand ground", "No attack"]

## Invaders wear black (no lord colour is this dark).
const ENEMY_COLOR := Color("222226")

var game: Game
var side: int = Side.FRIENDLY
var type: int = Balance.UnitType.LIGHT
## HexMap.PLAYER, a lord id, or -1 for enemies.
var owner_id := 0
var home_castle: Castle
## The tile whose troop quota this soldier fills (friendlies only).
var origin_hex := Vector2i.ZERO
## For champions: the retainer card they embody.
var champion_card: Card = null
var max_hp := 1.0
var hp := 1.0
var attack := 1.0
var cooldown := 1.0
var speed := 50.0
var color := Color.WHITE
var letter := "?"
var alive := true
## Enemies: set once they first stand on explored land. From then on they can't go back
## into the fog (see explored_only).
var left_fog := false
var stance: int = Stance.AGGRESSIVE
var selected := false
## Enemies are only visible (and only targeted by friendlies) while on a placed tile.
var spotted := true

## A Unit or a Castle.
var target: Node2D = null
var has_order := false
var order_point := Vector2.ZERO
var idle_offset := Vector2.ZERO
## Where you posted this soldier in the build phase (Vector2.INF: at its castle).
## Posted soldiers wait there and respond to enemies around it instead of the castle.
var post := Vector2.INF

## Candidates _pick_target examines before settling (nearest first).
const PICK_LOOK_LIMIT := 8

var _attack_timer := 0.0
## Starts at a random point so soldiers don't all rethink on the same tick.
var _retarget_timer := randf() * Balance.RETARGET_INTERVAL
var _path := PackedVector2Array()
var _path_goal := Vector2.INF
var _repath_timer := 0.0
var _strict_timer := 0.0
## The goal last seen in a clear straight line (Vector2.INF: none), and when to re-check.
var _clear_goal := Vector2.INF
var _line_check_timer := 0.0
var _shortcut_timer := 0.0
var _reveal_timer := 0.0
var _flash := 0.0
var _facing := Vector2.RIGHT

var _view: Node3D
var _body: Node3D
var _mat: StandardMaterial3D
var _select_ring: MeshInstance3D
var _hp_bar: HpBar3D
var _order_line: MeshInstance3D
var _target_line: MeshInstance3D
var _marker: MeshInstance3D
var _last_pos := Vector2.ZERO
var _walk_t := 0.0
## Height of the ground under the soldier (world units), eased so steps between tiles
## don't pop.
var ground_y := NAN
var _ground := 0.0
var _ground_pos := Vector2.INF
var _ground_age := 0.0
var _lunge := 0.0


func setup(g: Game, s: int, t: int, unit_owner: int, castle: Castle, col: Color) -> void:
	game = g
	side = s
	type = t
	owner_id = unit_owner
	home_castle = castle
	color = col
	var stats: Dictionary = Balance.UNITS[t]
	var mult := Balance.ENEMY_STAT_MULT * Waves.toughness(g.wave) if s == Side.ENEMY else 1.0
	max_hp = stats["hp"] * mult
	hp = max_hp
	attack = stats["attack"] * mult
	cooldown = stats["cooldown"]
	speed = stats["speed"]
	letter = stats["letter"]
	if s == Side.ENEMY:
		spotted = false
		visible = false


func hex() -> Vector2i:
	return game.hex_map.hex_at(position)


## Captains raise every soldier's attack; a banneret, woodsman or sergeant raises
## their own troop type's.
func attack_mult() -> float:
	if side != Side.FRIENDLY or game == null:
		return 1.0
	var mult := 1.0
	if owner_id > 0 and game.lords.has(owner_id):
		mult = (game.lords[owner_id] as Lord).attack_mult()
	elif owner_id == HexMap.PLAYER:
		mult = game.player_attack_mult()
	for t in Balance.TRAIT_TROOP_TYPE:
		if Balance.TRAIT_TROOP_TYPE[t] == type:
			mult += Balance.TRAIT_TROOP_ATTACK * game.trait_count(owner_id, t)
	return mult


func give_order(point: Vector2) -> void:
	has_order = true
	order_point = point
	target = null
	_retarget_timer = 0.0


func clear_order() -> void:
	has_order = false
	target = null


func reassign(castle: Castle, offset: Vector2) -> void:
	home_castle = castle
	idle_offset = offset
	post = Vector2.INF
	clear_order()


func take_damage(amount: float, attacker: Unit) -> void:
	if not alive:
		return
	hp -= amount
	_flash = 0.12
	if hp <= 0.0:
		die()
		return
	# Our target may have been freed since we last thought; forget it.
	if not _target_alive():
		target = null
	# Retaliate if we weren't already fighting a soldier (and are allowed to fight).
	if attacker != null and attacker.alive and not (target is Unit) and not has_order and stance != Stance.NO_ATTACK:
		target = attacker


func die() -> void:
	if not alive:
		return
	alive = false
	if visible:
		game.spawn_fx(Fx.Kind.PUFF, position, color)
		game.sfx.play("death", position)
	game.on_unit_died(self)
	queue_free()


# --- Per-frame ---------------------------------------------------------------

func _physics_process(delta: float) -> void:
	if not alive or not game.is_running():
		return
	_attack_timer = maxf(0.0, _attack_timer - delta)
	_retarget_timer -= delta
	_flash -= delta
	if side == Side.ENEMY:
		if not left_fog and game.hex_map.is_placed(hex()):
			left_fog = true
		_think_enemy()
	else:
		_think_friendly()
	_act(delta)
	if side == Side.ENEMY:
		_reveal_timer -= delta
		# Spotted on placed land, or briefly after attacking.
		var now_spotted := game.hex_map.is_placed(hex()) or _reveal_timer > 0.0
		if now_spotted != spotted:
			spotted = now_spotted
			visible = spotted


## Whether this soldier is kept out of the fog: your troops always, enemies once they've
## stepped out of it.
func explored_only() -> bool:
	return side == Side.FRIENDLY or left_fog


func _target_alive() -> bool:
	if target == null or not is_instance_valid(target):
		return false
	if target is Unit:
		return (target as Unit).alive
	if target is Castle:
		return (target as Castle).alive
	if target is Improvement:
		return (target as Improvement).alive
	return false


func _think_friendly() -> void:
	if not _target_alive():
		target = null
	elif target is Unit and not _wants_target(target as Unit):
		target = null
	if target == null and _retarget_timer <= 0.0:
		_retarget_timer = Balance.RETARGET_INTERVAL
		var ref := order_point if has_order else position
		var candidates: Array = []
		for e: Unit in game.live_enemies():
			if e.alive and e.spotted and _wants_target(e):
				candidates.append(e)
		target = _pick_target(candidates, ref)


## Whether this friendly is allowed to fight `e` right now.
## Player troops defend all territory near their castle; vassals only their lord's land.
func _wants_target(e: Unit) -> bool:
	if stance == Stance.NO_ATTACK:
		return false
	if stance == Stance.STAND_GROUND:
		return e.spotted and e.position.distance_to(position) <= Balance.ATTACK_RANGE + Balance.UNIT_RADIUS * 2.0
	if has_order:
		return e == target or e.position.distance_to(order_point) <= Balance.ORDER_TARGET_RADIUS
	if home_castle == null or not is_instance_valid(home_castle):
		return false
	var eh := e.hex()
	if owner_id == HexMap.PLAYER and stance == Stance.DEFENSIVE:
		var anchor := post if post != Vector2.INF else home_castle.position
		var hex_step := game.hex_map.hex_size * sqrt(3.0)
		var reach := (Balance.DEFENSIVE_LEASH_HEXES + (0.5 if e == target else 0.0)) * hex_step
		return e.spotted and e.position.distance_to(anchor) <= reach
	if owner_id == HexMap.PLAYER:
		var leash := Balance.RESPONSE_RADIUS + (2 if e == target else 0)
		var center := game.hex_map.hex_at(post) if post != Vector2.INF else home_castle.hex
		return e.spotted and HexCoord.distance(eh, center) <= leash
	# Vassals take on enemies standing on their lord's land, or enemies attacking them,
	# and chase no further than the leash beyond that land. They never defend other lords.
	var map := game.hex_map
	if map.owner_of(eh) == owner_id:
		return true
	var engaged := e == target or e.target == self
	return engaged and map.near_land_of(eh, owner_id, Balance.VASSAL_LEASH_HEXES) \
		and map.near_land_of(hex(), owner_id, Balance.VASSAL_LEASH_HEXES)


func _think_enemy() -> void:
	if not _target_alive():
		target = null
	elif target is Unit and position.distance_to(target.position) > Balance.ENEMY_ENGAGE_RANGE * 2.0:
		target = null
	if not (target is Unit) and _retarget_timer <= 0.0:
		_retarget_timer = Balance.RETARGET_INTERVAL
		var candidates: Array = []
		for f: Unit in game.units_near(position, Balance.ENEMY_ENGAGE_RANGE):
			if f.side == Side.FRIENDLY and f.alive and f.position.distance_to(position) <= Balance.ENEMY_ENGAGE_RANGE:
				candidates.append(f)
		var picked := _pick_target(candidates, position)
		if picked != null:
			target = picked
		elif not (target is Improvement) and _nearby_improvement() != null:
			# Wreck improvements on the way.
			target = _nearby_improvement()
		elif target == null:
			target = game.nearest_reachable_castle(position, explored_only())
			if target == null:
				# Every castle is walled off by mountains: this enemy gives up and leaves the field.
				die()


## The nearest standing improvement within engage range that we can walk to.
func _nearby_improvement() -> Improvement:
	var best: Improvement = null
	var best_d := Balance.ENEMY_ENGAGE_RANGE
	for imp in game.improvement_nodes.values():
		var d := position.distance_to(imp.position)
		if imp.alive and d <= best_d and _reachable(imp):
			best_d = d
			best = imp
	return best


func _pick_target(candidates: Array, ref: Vector2) -> Node2D:
	if candidates.is_empty():
		return null
	candidates.sort_custom(func(a, b): return a.position.distance_squared_to(ref) < b.position.distance_squared_to(ref))
	# Nearest first. Reachability and blocking are costly, so only the nearest few are
	# checked: the first unblocked one wins, else the nearest reachable.
	var first_reachable: Node2D = null
	var looked := 0
	for c in candidates:
		looked += 1
		if looked > PICK_LOOK_LIMIT:
			break
		if not _reachable(c):
			continue
		if first_reachable == null:
			first_reachable = c
		if not _blocked(c):
			return c
	return first_reachable


## Can we walk to `other` at all (mountains permitting)?
func _reachable(other: Node2D) -> bool:
	var map := game.hex_map
	var eo := explored_only()
	return map.segment_passable(position, other.position, eo) or not map.find_path(position, other.position, eo).is_empty()


## True if another soldier stands on the straight line between us and `other`.
func _blocked(other: Node2D) -> bool:
	var r := Balance.UNIT_RADIUS * 1.5
	for u: Unit in game.units_near_segment(position, other.position, r):
		if u == self or u == other or not u.alive:
			continue
		var p := Geometry2D.get_closest_point_to_segment(u.position, position, other.position)
		if p.distance_to(u.position) < r:
			return true
	return false


func _act(delta: float) -> void:
	if _walk_out_of_mountain(delta):
		return
	_drop_blocked_goals()
	var goal := Vector2.ZERO
	var reach := 4.0
	var close_in := false
	if target != null:
		goal = target.position
		reach = Balance.ATTACK_RANGE + (Castle.RADIUS if target is Castle else (Improvement.RADIUS if target is Improvement else 0.0))
		if position.distance_to(goal) <= reach:
			if game.hex_map.is_placed(hex()):
				if _attack_timer <= 0.0:
					_strike()
				return
			# No attacking out of the fog (decided Dec 4): an enemy in reach but still in
			# the fog keeps coming until it stands on explored land. It heads for the middle
			# of the target's hex: a soldier at the border would otherwise keep it (by crowd
			# spacing) just outside, in the fog, forever.
			close_in = true
			goal = game.hex_map.hex_center(game.hex_map.hex_at(target.position))
		if stance == Stance.STAND_GROUND and not has_order:
			return
	elif has_order:
		goal = order_point
	elif stance == Stance.STAND_GROUND:
		# Holds wherever it stands until you order it elsewhere.
		return
	elif side == Side.FRIENDLY and home_castle != null and is_instance_valid(home_castle) and home_castle.alive:
		goal = post if post != Vector2.INF else home_castle.position + idle_offset
	else:
		return
	if close_in or position.distance_to(goal) > reach:
		_move_toward(goal, delta)


## Second check against mountains (decided Dec 3): a mountain can land where soldiers
## stand, and a corner can be clipped. Ordinary movement refuses any step onto a
## mountain (or into the fog, for those kept out of it), so a soldier inside one would
## never get out: walk straight to the nearest open hex instead, ignoring the terrain.
func _walk_out_of_mountain(delta: float) -> bool:
	var map := game.hex_map
	var eo := explored_only()
	if map.is_passable_at(position, eo):
		return false
	var exit := map.nearest_open_center(position, eo)
	if exit == Vector2.INF:
		return false
	var dir := exit - position
	if dir.length() > 0.01:
		_facing = dir.normalized()
	position = position.move_toward(exit, speed * 1.5 * delta)
	_path = PackedVector2Array()
	_strict_timer = 1.0
	return true


## A waiting spot, post or order that a mountain has since covered (or that lies in the
## fog) is unreachable: move the waiting spot, and drop the post or order.
func _drop_blocked_goals() -> void:
	var map := game.hex_map
	var eo := explored_only()
	if has_order and not map.is_passable_at(order_point, eo):
		clear_order()
	if post != Vector2.INF and not map.is_passable_at(post, eo):
		post = Vector2.INF
	if side == Side.FRIENDLY and home_castle != null and is_instance_valid(home_castle) and home_castle.alive \
			and not map.is_passable_at(home_castle.position + idle_offset, true):
		idle_offset = game.idle_slot(home_castle)


func _strike() -> void:
	_attack_timer = cooldown
	_reveal_timer = 2.0
	_facing = (target.position - position).normalized()
	_lunge = 0.15
	if visible or target.visible:
		game.spawn_fx(Fx.Kind.SPARK, position.lerp(target.position, 0.6), Color.WHITE)
		game.sfx.play("hit" if target is Unit else "castle_hit", position)
	if target is Unit:
		var t := target as Unit
		t.take_damage(Combat.damage(self, t, game.hex_map), self)
	elif target is Castle:
		(target as Castle).take_damage(attack * attack_mult() * Balance.CASTLE_DAMAGE_TAKEN_MULT)
	elif target is Improvement:
		(target as Improvement).take_damage(attack * attack_mult() * Balance.CASTLE_DAMAGE_TAKEN_MULT)


func _move_toward(goal: Vector2, delta: float) -> void:
	var map := game.hex_map
	var eo := explored_only()
	var next := goal
	_strict_timer -= delta
	var strict := _strict_timer > 0.0
	# A clear straight line stays clear as we walk along it, so it's checked once per goal
	# (re-checked now and then, since crowding nudges us sideways, and when a chased
	# target has moved off). Any corner it misses is caught by the step check below.
	_line_check_timer -= delta
	var tol := map.hex_size * 0.25
	if strict or _line_check_timer <= 0.0 or _clear_goal.distance_squared_to(goal) > tol * tol:
		_line_check_timer = 0.5
		_clear_goal = goal if not strict and map.segment_passable(position, goal, eo) else Vector2.INF
	if _clear_goal == Vector2.INF:
		_repath_timer -= delta
		if _path.is_empty() or _repath_timer <= 0.0 or _path_goal.distance_to(goal) > map.hex_size * 0.5:
			_path = map.find_path(position, goal, eo)
			_path_goal = goal
			_repath_timer = 0.5
			if _path.is_empty():
				# Path cut off: drop the target (or order) and pick again next think.
				if target != null:
					target = null
				elif has_order:
					clear_order()
				return
		# Skip ahead along the path when there's a clear shortcut — except in strict mode,
		# where we only advance on reaching a waypoint (adjacent hex centers never clip a mountain).
		# The shortcut is looked for a few times a second, not every tick.
		_shortcut_timer -= delta
		var look := not strict and _shortcut_timer <= 0.0
		if look:
			_shortcut_timer = 0.2
		while _path.size() > 1 and (position.distance_to(_path[0]) < 6.0 \
				or (look and map.segment_passable(position, _path[1], eo))):
			_path.remove_at(0)
		next = _path[0]
	else:
		_path = PackedVector2Array()
	var dir := next - position
	var dist := dir.length()
	if dist < 0.01:
		return
	var step := minf(speed * Balance.TERRAIN_SPEED.get(map.terrain_at(hex()), 1.0) * delta, dist)
	_facing = dir / dist
	var new_pos := position + _facing * step
	if map.is_passable_at(new_pos, eo):
		position = new_pos
	else:
		# Clipped a mountain corner the coarse line check missed: fall back to our own hex
		# center (always reachable in a straight line) and follow waypoints strictly for a bit.
		position = position.move_toward(map.hex_center(hex()), step)
		_strict_timer = 1.5
		_clear_goal = Vector2.INF
		_path = PackedVector2Array()


# --- 3D view -----------------------------------------------------------------

## Hand-made models (art/units.blend), facing +X. "<Name>_Team" meshes take the owner's
## colour; everything else is vertex-coloured.
const MODEL_PATHS := {
	Balance.UnitType.LIGHT: "res://assets/models/units/light.glb",
	Balance.UnitType.HEAVY: "res://assets/models/units/heavy.glb",
	Balance.UnitType.KNIGHT: "res://assets/models/units/knight.glb",
	Balance.UnitType.CHAMPION: "res://assets/models/units/champion.glb",
}
## Top of each model's head (helmet, plume or crown), in world units.
const MODEL_TOPS := {
	Balance.UnitType.LIGHT: 0.52,
	Balance.UnitType.HEAVY: 0.58,
	Balance.UnitType.KNIGHT: 0.78,
	Balance.UnitType.CHAMPION: 0.83,
}

static var _scenes: Dictionary = {}
static var _vc_mat: StandardMaterial3D
static var _vc_flash_mat: StandardMaterial3D

## Vertex-coloured meshes of the model, swapped to a bright material while hit.
var _vc_meshes: Array[MeshInstance3D] = []
var _flashing := false


func _ready() -> void:
	_view = Node3D.new()
	add_child(_view)
	_body = Node3D.new()
	_view.add_child(_body)
	_mat = View3D.own_mat(color)
	_build_model()
	_select_ring = View3D.part(_view, View3D.torus(0.26, 0.31), View3D.mat(Color.WHITE, true), Vector3(0, 0.02, 0))
	_select_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_hp_bar = HpBar3D.new(0.4)
	_hp_bar.position = Vector3(0, MODEL_TOPS[type] + 0.14, 0)
	_view.add_child(_hp_bar)
	_order_line = View3D.new_line(_view, Color(1, 1, 1, 0.35))
	_target_line = View3D.new_line(_view, Color(color, 0.7))
	_marker = View3D.part(_view, View3D.cylinder(0.07, 0.07, 0.02, 8), View3D.mat(Color.WHITE, true))
	_marker.top_level = true
	_marker.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_last_pos = position
	_sync_view(0.0)


static func _model_scene(unit_type: int) -> PackedScene:
	if not _scenes.has(unit_type):
		_scenes[unit_type] = load(MODEL_PATHS[unit_type])
	return _scenes[unit_type]


static func _vertex_color_mat(bright: bool) -> StandardMaterial3D:
	if _vc_mat == null:
		_vc_mat = StandardMaterial3D.new()
		_vc_mat.vertex_color_use_as_albedo = true
		_vc_mat.roughness = 0.8
		_vc_flash_mat = _vc_mat.duplicate()
		_vc_flash_mat.emission_enabled = true
		_vc_flash_mat.emission = Color(1, 1, 1)
		_vc_flash_mat.emission_energy_multiplier = 0.6
	return _vc_flash_mat if bright else _vc_mat


## The soldier's model, facing local +X. About 0.55 world units tall (mounted knights and
## champions about 0.85).
func _build_model() -> void:
	var model := _model_scene(type).instantiate() as Node3D
	_body.add_child(model)
	for n in model.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.name.ends_with("_Team"):
			mi.material_override = _mat
		else:
			mi.material_override = _vertex_color_mat(false)
			_vc_meshes.append(mi)
	if type == Balance.UnitType.CHAMPION:
		# Champions carry their initial overhead.
		var label := Label3D.new()
		label.text = letter
		label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		label.font_size = 64
		label.outline_size = 14
		label.pixel_size = 0.004
		label.position = Vector3(0, MODEL_TOPS[type] + 0.3, 0)
		_view.add_child(label)


func _process(delta: float) -> void:
	_sync_view(delta)


func _ground_at(p: Vector2) -> float:
	return game.hex_map.ground_height(p) if game != null else 0.0


func _sync_view(delta: float) -> void:
	_view.visible = visible
	if not visible:
		return
	# Bob while walking; lunge forward on a strike.
	var moved := position.distance_to(_last_pos)
	_last_pos = position
	if delta > 0.0 and moved > 0.05:
		_walk_t += delta * 10.0
	_lunge = maxf(0.0, _lunge - delta)
	var bob := absf(sin(_walk_t)) * 0.04 if moved > 0.05 else 0.0
	# The ground lookup is costly: redo it once we've moved a little, or every half second
	# (the tile underfoot may have been raised).
	_ground_age += delta
	if position.distance_squared_to(_ground_pos) > 1.0 or _ground_age > 0.5:
		_ground_pos = position
		_ground_age = 0.0
		_ground = _ground_at(position)
	var ground := _ground
	ground_y = ground if is_nan(ground_y) or delta <= 0.0 else lerpf(ground_y, ground, minf(1.0, delta * 14.0))
	_view.position = View3D.to3(position, ground_y)
	_body.rotation.y = View3D.yaw(_facing)
	_body.position = Vector3(_facing.x, 0, _facing.y) * (_lunge / 0.15) * 0.12 + Vector3(0, bob, 0)
	_mat.albedo_color = color.lerp(Color.WHITE, 0.7) if _flash > 0.0 else color
	if (_flash > 0.0) != _flashing:
		_flashing = _flash > 0.0
		for mi in _vc_meshes:
			mi.material_override = _vertex_color_mat(_flashing)
	_select_ring.visible = selected
	_hp_bar.set_fraction(hp / max_hp, Color("6fd86f"))
	var marker_at := Vector2.INF
	if selected and has_order:
		marker_at = order_point
	elif selected and post != Vector2.INF:
		marker_at = post
	_marker.visible = marker_at != Vector2.INF
	if _marker.visible:
		var marker_y := _ground_at(marker_at)
		_marker.global_position = View3D.to3(marker_at, marker_y + 0.02)
		View3D.stretch_line(_order_line, View3D.to3(position, ground_y + 0.03), View3D.to3(marker_at, marker_y + 0.03), 0.015)
	else:
		_order_line.visible = false
	if game != null and game.debug_overlay and _target_alive():
		View3D.stretch_line(_target_line, View3D.to3(position, ground_y + 0.3), View3D.to3(target.position, _ground_at(target.position) + 0.3), 0.012)
	else:
		_target_line.visible = false
