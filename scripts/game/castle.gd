class_name Castle
extends Node2D
## A castle on a hex. Soldiers are bound to a castle; new troops from land report to one.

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
var game: Game

var _shot_timer := 0.0
var _last_shot := Vector2.ZERO
var _shot_flash := 0.0

var _view: Node3D
var _model: Node3D
var _view_key: Array = []
var _hp_bar: HpBar3D
var _shot_line: MeshInstance3D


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


func take_damage(amount: float) -> void:
	if not alive:
		return
	hp = maxf(0.0, hp - amount)
	if hp <= 0.0:
		alive = false
		fallen.emit(self)


func repair(fraction: float) -> void:
	hp = minf(max_hp, hp + max_hp * fraction)


# --- 3D view -----------------------------------------------------------------

func _ready() -> void:
	_view = Node3D.new()
	add_child(_view)
	_hp_bar = HpBar3D.new(0.9 if is_home else 0.7, true)
	_view.add_child(_hp_bar)
	_shot_line = View3D.new_line(_view, Color(1, 1, 0.8))


func _process(_delta: float) -> void:
	_view.position = View3D.to3(position)
	var key := [level, color, is_home, alive]
	if key != _view_key:
		_view_key = key
		_rebuild()
	var frac := hp / max_hp
	_hp_bar.set_fraction(frac, Color("6fd86f") if frac > 0.4 else Color("e0a040"))
	_hp_bar.visible = alive
	if _shot_flash > 0.0:
		var top := _view.position + Vector3(0, _tower_height(), 0)
		View3D.stretch_line(_shot_line, top, View3D.to3(position + _last_shot, 0.25), 0.025)
	else:
		_shot_line.visible = false


func _tower_height() -> float:
	return (0.5 if is_home else 0.38) + 0.12 * level


func _rebuild() -> void:
	if _model != null:
		_model.queue_free()
	_model = Node3D.new()
	_view.add_child(_model)
	var s := 0.45 if is_home else 0.33
	var stone := Color("b9b4a8") if alive else Color("5a5650")
	var wall_h := s * 0.8
	var tower_h := _tower_height()
	var stone_mat := View3D.mat(stone)
	var dark_mat := View3D.mat(stone.darkened(0.15))
	# Keep in the middle.
	View3D.part(_model, View3D.box(Vector3(s * 0.9, wall_h * 1.5, s * 0.9)), dark_mat, Vector3(0, wall_h * 0.75, 0))
	# Curtain walls between four corner towers.
	for side in 4:
		var a := side * PI * 0.5
		var out := Vector3(cos(a), 0, sin(a)) * s
		var w := View3D.part(_model, View3D.box(Vector3(0.08, wall_h, s * 2.0)), stone_mat, out + Vector3(0, wall_h * 0.5, 0))
		w.rotation.y = -a
		# Battlements.
		for m in 3:
			var along := Vector3(-sin(a), 0, cos(a)) * (m - 1) * s * 0.6
			View3D.part(_model, View3D.box(Vector3(0.1, 0.07, 0.1)), stone_mat, out + along + Vector3(0, wall_h + 0.035, 0))
	for corner in 4:
		var a := PI * 0.25 + corner * PI * 0.5
		var p := Vector3(cos(a), 0, sin(a)) * s * 1.414
		View3D.part(_model, View3D.cylinder(0.09, 0.1, tower_h, 8), dark_mat, p + Vector3(0, tower_h * 0.5, 0))
		View3D.part(_model, View3D.cylinder(0.0, 0.13, 0.16, 8), View3D.mat(Color("6d4a3a")), p + Vector3(0, tower_h + 0.08, 0))
	# Gate facing the camera.
	View3D.part(_model, View3D.box(Vector3(s * 0.4, wall_h * 0.7, 0.1)), View3D.mat(Color(0.15, 0.1, 0.08)), Vector3(0, wall_h * 0.35, s + 0.02))
	if not alive:
		return
	# Banner in the owner's colour on top of the keep.
	var pole_base := Vector3(0, wall_h * 1.5, 0)
	View3D.part(_model, View3D.cylinder(0.012, 0.012, 0.5, 4), View3D.mat(Color("5b3a22")), pole_base + Vector3(0, 0.25, 0))
	View3D.part(_model, View3D.box(Vector3(0.28, 0.16, 0.02)), View3D.mat(color), pole_base + Vector3(0.14, 0.41, 0))
	if is_home:
		View3D.part(_model, View3D.sphere(0.05, 8), View3D.mat(Color("f2d36b")), pole_base + Vector3(0, 0.52, 0))
	# A gold stud on the front wall per level.
	for i in level:
		View3D.part(_model, View3D.sphere(0.035, 6), View3D.mat(Color("f2d36b")), Vector3(-s + 0.12 + i * 0.12, wall_h * 0.85, s + 0.05))
	_hp_bar.position = Vector3(0, tower_h + 0.35, 0)
