class_name Unit
extends Node2D
## A single soldier. Moves fluidly; uses the hex graph only to route around mountains.
##
## Targeting rule: attack the nearest enemy reachable without passing through another
## soldier. Stick with it until it dies or the path is cut off, then pick the next.
## Under a direct order, "nearest" is measured from the order point.

enum Side { FRIENDLY, ENEMY }

const ENEMY_COLOR := Color("d04a3a")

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

var _attack_timer := 0.0
var _retarget_timer := 0.0
var _path := PackedVector2Array()
var _path_goal := Vector2.INF
var _repath_timer := 0.0
var _strict_timer := 0.0
var _reveal_timer := 0.0
var _flash := 0.0
var _facing := Vector2.RIGHT


func setup(g: Game, s: int, t: int, unit_owner: int, castle: Castle, col: Color) -> void:
	game = g
	side = s
	type = t
	owner_id = unit_owner
	home_castle = castle
	color = col
	var stats: Dictionary = Balance.UNITS[t]
	var mult := Balance.ENEMY_STAT_MULT if s == Side.ENEMY else 1.0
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


func attack_mult() -> float:
	if owner_id > 0 and game.lords.has(owner_id):
		return (game.lords[owner_id] as Lord).attack_mult()
	return 1.0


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
	queue_redraw()
	if hp <= 0.0:
		die()
		return
	# Our target may have been freed since we last thought; forget it.
	if not _target_alive():
		target = null
	# Retaliate if we weren't already fighting a soldier.
	if attacker != null and attacker.alive and not (target is Unit) and not has_order:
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
		_think_enemy()
	else:
		_think_friendly()
	_act(delta)
	if side == Side.ENEMY:
		_reveal_timer -= delta
		# Spotted on placed land, or briefly after attacking (even from the fog).
		var now_spotted := game.hex_map.is_placed(hex()) or _reveal_timer > 0.0
		if now_spotted != spotted:
			spotted = now_spotted
			visible = spotted
	queue_redraw()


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
		for e in game.enemies():
			if e.spotted and _wants_target(e):
				candidates.append(e)
		target = _pick_target(candidates, ref)


## Whether this friendly is allowed to fight `e` right now.
## Player troops defend all territory near their castle; vassals only their lord's land.
func _wants_target(e: Unit) -> bool:
	if has_order:
		return e == target or e.position.distance_to(order_point) <= Balance.ORDER_TARGET_RADIUS
	if home_castle == null or not is_instance_valid(home_castle):
		return false
	var eh := e.hex()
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
		for f in game.friendlies():
			if f.position.distance_to(position) <= Balance.ENEMY_ENGAGE_RANGE:
				candidates.append(f)
		var picked := _pick_target(candidates, position)
		if picked != null:
			target = picked
		elif not (target is Improvement) and _nearby_improvement() != null:
			# Wreck improvements on the way.
			target = _nearby_improvement()
		elif target == null:
			target = game.nearest_reachable_castle(position)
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
	var reachable: Array = []
	for c in candidates:
		if _reachable(c):
			reachable.append(c)
	if reachable.is_empty():
		return null
	for c in reachable:
		if not _blocked(c):
			return c
	return reachable[0]


## Can we walk to `other` at all (mountains permitting)?
func _reachable(other: Node2D) -> bool:
	var map := game.hex_map
	return map.segment_passable(position, other.position) or not map.find_path(position, other.position).is_empty()


## True if another soldier stands on the straight line between us and `other`.
func _blocked(other: Node2D) -> bool:
	var r := Balance.UNIT_RADIUS * 1.5
	for u in game.units:
		if u == self or u == other or not u.alive:
			continue
		var p := Geometry2D.get_closest_point_to_segment(u.position, position, other.position)
		if p.distance_to(u.position) < r:
			return true
	return false


func _act(delta: float) -> void:
	var goal := Vector2.ZERO
	var reach := 4.0
	if target != null:
		goal = target.position
		reach = Balance.ATTACK_RANGE + (Castle.RADIUS if target is Castle else (Improvement.RADIUS if target is Improvement else 0.0))
		if position.distance_to(goal) <= reach:
			if _attack_timer <= 0.0:
				_strike()
			_separate()
			return
	elif has_order:
		goal = order_point
	elif side == Side.FRIENDLY and home_castle != null and is_instance_valid(home_castle) and home_castle.alive:
		goal = post if post != Vector2.INF else home_castle.position + idle_offset
	else:
		_separate()
		return
	if position.distance_to(goal) > reach:
		_move_toward(goal, delta)
	_separate()


func _strike() -> void:
	_attack_timer = cooldown
	_reveal_timer = 2.0
	_facing = (target.position - position).normalized()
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
	var next := goal
	_strict_timer -= delta
	var strict := _strict_timer > 0.0
	if strict or not map.segment_passable(position, goal):
		_repath_timer -= delta
		if _path.is_empty() or _repath_timer <= 0.0 or _path_goal.distance_to(goal) > map.hex_size * 0.5:
			_path = map.find_path(position, goal)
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
		while _path.size() > 1 and (position.distance_to(_path[0]) < 6.0 \
				or (not strict and map.segment_passable(position, _path[1]))):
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
	if map.is_passable_at(new_pos):
		position = new_pos
	else:
		# Clipped a mountain corner the coarse line check missed: fall back to our own hex
		# center (always reachable in a straight line) and follow waypoints strictly for a bit.
		position = position.move_toward(map.hex_center(hex()), step)
		_strict_timer = 1.5
		_path = PackedVector2Array()


func _separate() -> void:
	var min_d := Balance.UNIT_RADIUS * 2.0
	for u in game.units:
		if u == self or not u.alive:
			continue
		var d := position - u.position
		var l := d.length()
		if l >= min_d:
			continue
		var away := d / l if l > 0.01 else Vector2.RIGHT.rotated(randf() * TAU)
		var p := position + away * (min_d - l) * 0.5
		if game.hex_map.is_passable_at(p):
			position = p


func _draw() -> void:
	var r := Balance.UNIT_RADIUS
	var ink := Color(0, 0, 0, 0.75)
	var body := color.lerp(Color.WHITE, 0.7) if _flash > 0.0 else color
	var steel := Color("d8dde3")
	var f := _facing
	# Ground shadow.
	draw_circle(Vector2(1.5, 2.5), r * 0.9, Color(0, 0, 0, 0.25))
	if selected:
		draw_arc(Vector2.ZERO, r + 4.0, 0.0, TAU, 20, Color.WHITE, 2.0)
	match type:
		Balance.UnitType.LIGHT:
			# Spearman: small round body, long spear held forward.
			draw_line(-f * r * 0.6, f * r * 1.9, Color("7a5230"), 1.5)
			draw_colored_polygon(PackedVector2Array([
				f * r * 2.3, f * r * 1.7 + f.orthogonal() * 2.0, f * r * 1.7 - f.orthogonal() * 2.0]), steel)
			draw_circle(Vector2.ZERO, r * 0.75, body)
			draw_arc(Vector2.ZERO, r * 0.75, 0.0, TAU, 16, ink, 1.5)
		Balance.UnitType.HEAVY:
			# Shieldbearer: big kite shield, short sword.
			draw_line(f.orthogonal() * r * 0.6, f.orthogonal() * r * 0.6 + f * r * 1.3, steel, 2.0)
			var shield := PackedVector2Array([
				Vector2(-r, -r * 0.85), Vector2(r, -r * 0.85), Vector2(r, r * 0.25),
				Vector2(0, r * 1.15), Vector2(-r, r * 0.25)])
			draw_colored_polygon(shield, body)
			shield.append(shield[0])
			draw_polyline(shield, ink, 1.5)
			draw_line(Vector2(0, -r * 0.6), Vector2(0, r * 0.7), body.darkened(0.35), 2.0)
		Balance.UnitType.KNIGHT:
			# Knight: large mount, lance couched forward, plume.
			draw_line(-f * r * 0.4, f * r * 2.6, Color("c9a86a"), 2.0)
			draw_circle(f * r * 2.6, 1.6, steel)
			draw_circle(Vector2.ZERO, r * 1.05, body)
			draw_arc(Vector2.ZERO, r * 1.05, 0.0, TAU, 20, ink, 1.5)
			draw_arc(Vector2.ZERO, r * 0.6, 0.0, TAU, 16, body.darkened(0.3), 1.5)
			draw_colored_polygon(PackedVector2Array([
				Vector2(-2, -r * 0.9), Vector2(2, -r * 0.9), Vector2(5, -r * 1.7)]), Color("f2d36b"))
		Balance.UnitType.CHAMPION:
			# Champion: big body ringed in gold, sword raised, their initial on the chest.
			var gold := Color("f2d36b")
			draw_line(f.orthogonal() * r * 0.8, f.orthogonal() * r * 0.8 + f * r * 1.9, steel, 2.5)
			draw_circle(Vector2.ZERO, r * 1.3, body)
			draw_arc(Vector2.ZERO, r * 1.3, 0.0, TAU, 24, gold, 2.5)
			draw_arc(Vector2.ZERO, r * 1.3 + 2.0, 0.0, TAU, 24, ink, 1.0)
			draw_string(ThemeDB.fallback_font, Vector2(-r, 4), letter, HORIZONTAL_ALIGNMENT_CENTER, r * 2.0, 12, Color.WHITE)
	if hp < max_hp:
		draw_rect(Rect2(-r, -r - 6.0, r * 2.0, 3.0), Color(0, 0, 0, 0.6))
		draw_rect(Rect2(-r, -r - 6.0, r * 2.0 * hp / max_hp, 3.0), Color("6fd86f"))
	if game.debug_overlay and _target_alive():
		draw_line(Vector2.ZERO, target.position - position, Color(color, 0.7), 1.0)
	if selected and post != Vector2.INF and not has_order:
		draw_line(Vector2.ZERO, post - position, Color(1, 1, 1, 0.2), 1.0)
		draw_arc(post - position, 3.0, 0.0, TAU, 8, Color(1, 1, 1, 0.5), 1.0)
	if selected and has_order:
		var p := order_point - position
		draw_line(Vector2.ZERO, p, Color(1, 1, 1, 0.3), 1.0)
		draw_circle(p, 3.0, Color.WHITE)
