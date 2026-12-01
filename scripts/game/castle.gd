class_name Castle
extends Node2D
## A castle on a hex. Soldiers are bound to a castle; knights train here over several phases.

signal fallen(castle: Castle)

const RADIUS := 16.0

var hex := Vector2i.ZERO
var owner_id := 0
var is_home := false
var level := 1
var max_hp := 200.0
var hp := 200.0
var color := Color.WHITE
var alive := true
## Queue of {"type": int, "phases_left": int}.
var training: Array = []
var game: Game

var _shot_timer := 0.0
var _last_shot := Vector2.ZERO
var _shot_flash := 0.0


func attack_power() -> float:
	var base := Balance.HOME_CASTLE_ATTACK if is_home else Balance.CASTLE_ATTACK
	return base + Balance.CASTLE_ATTACK_PER_LEVEL * (level - 1)


## Castles shoot the nearest spotted enemy in range.
func _physics_process(delta: float) -> void:
	if not alive or game == null or not game.is_running():
		return
	_shot_timer -= delta
	if _shot_flash > 0.0:
		_shot_flash -= delta
		queue_redraw()
	if _shot_timer > 0.0:
		return
	var best: Unit = null
	var best_d := Balance.CASTLE_ATTACK_RANGE
	for e in game.enemies():
		var d: float = e.position.distance_to(position)
		if e.spotted and d <= best_d:
			best_d = d
			best = e
	if best == null:
		return
	_shot_timer = Balance.CASTLE_ATTACK_COOLDOWN
	_last_shot = best.position - position
	_shot_flash = 0.15
	game.sfx.play("arrow", position)
	best.take_damage(attack_power(), null)
	queue_redraw()


func take_damage(amount: float) -> void:
	if not alive:
		return
	hp = maxf(0.0, hp - amount)
	queue_redraw()
	if hp <= 0.0:
		alive = false
		fallen.emit(self)


func repair(fraction: float) -> void:
	hp = minf(max_hp, hp + max_hp * fraction)
	queue_redraw()


func _draw() -> void:
	var s := 18.0 if is_home else 13.0
	var stone := Color("b9b4a8")
	var shade := stone.darkened(0.25)
	var ink := Color(0, 0, 0, 0.8)
	# Shadow
	draw_rect(Rect2(-s + 3, -s * 0.5 + 4, s * 2.0, s * 1.4), Color(0, 0, 0, 0.25))
	# Curtain wall
	var wall := Rect2(-s, -s * 0.5, s * 2.0, s * 1.3)
	draw_rect(wall, stone)
	draw_rect(Rect2(wall.position + Vector2(0, wall.size.y * 0.6), Vector2(wall.size.x, wall.size.y * 0.4)), shade)
	draw_rect(wall, ink, false, 1.5)
	# Corner towers grow with level
	var tower_h := s * (0.9 + 0.2 * level)
	for x in [-s - 3.0, s - 5.0]:
		var t := Rect2(x, s * 0.8 - tower_h, 8.0, tower_h)
		draw_rect(t, stone.darkened(0.08))
		draw_rect(t, ink, false, 1.2)
		draw_rect(Rect2(x - 1.0, t.position.y - 3.0, 10.0, 3.0), stone.darkened(0.08))
	# Battlements
	var merlon := s * 2.0 / 7.0
	for i in 4:
		draw_rect(Rect2(-s + i * 2.0 * merlon, -s * 0.5 - 3.0, merlon, 3.0), stone)
	# Gate
	draw_rect(Rect2(-s * 0.22, s * 0.3, s * 0.44, s * 0.5), Color(0.15, 0.1, 0.08))
	# Banner in the owner's colour
	var pole := Vector2(0, -s * 0.5)
	draw_line(pole, pole + Vector2(0, -s * 1.1), Color("5b3a22"), 1.5)
	var flag_top := pole + Vector2(0, -s * 1.1)
	draw_colored_polygon(PackedVector2Array([flag_top, flag_top + Vector2(s * 0.9, 3.0), flag_top + Vector2(0, 7.0)]), color)
	if is_home:
		draw_circle(Vector2(0, s * 0.05), 3.0, Color("f2d36b"))
	for i in level:
		draw_circle(Vector2(-s + 4.0 + i * 7.0, s * 0.8 + 6.0), 2.5, Color("f2d36b"))
	var bar := Rect2(-s, -s * 1.9 - 6.0, s * 2.0, 4.0)
	draw_rect(bar, Color(0, 0, 0, 0.6))
	var frac := hp / max_hp
	draw_rect(Rect2(bar.position, Vector2(bar.size.x * frac, bar.size.y)), Color("6fd86f") if frac > 0.4 else Color("e0a040"))
	if _shot_flash > 0.0:
		draw_line(Vector2(0, -s), _last_shot, Color(1, 1, 0.8, 0.8), 1.5)
