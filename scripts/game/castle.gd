class_name Castle
extends Node2D
## A castle on a hex. Soldiers are bound to a castle; new troops from land report to one.

signal fallen(castle: Castle)

const RADIUS := 16.0
## Hand-made model per level (art/castles.blend): 1 motte and bailey, 2 stone keep on a
## motte, 3 the keep inside a curtain wall.
const MODEL_PATH := "res://assets/models/castles/castle_%d.glb"
const MAX_MODEL_LEVEL := 3

static var _scenes: Dictionary = {}
static var _live_mat: StandardMaterial3D
static var _ruin_mat: StandardMaterial3D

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
## Foot of the banner pole on top of the keep, from the model's Banner node.
var _banner_base := Vector3.ZERO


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
	for e: Unit in game.live_enemies():
		if not e.alive:
			continue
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
	hp = maxf(game.castle_floor(self) if game != null else 0.0, hp - amount)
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
		if alive and game != null:
			# The tile under a castle takes its ground (the motte) from the castle's level.
			game.hex_map.castle_hexes[hex] = level
	var frac := hp / max_hp
	_hp_bar.set_fraction(frac, Color("6fd86f") if frac > 0.4 else Color("e0a040"))
	_hp_bar.visible = alive
	if _shot_flash > 0.0:
		var top := _view.position + Vector3(0, _tower_height(), 0)
		View3D.stretch_line(_shot_line, top, View3D.to3(position + _last_shot, 0.25), 0.025)
	else:
		_shot_line.visible = false


## The castle tile for this hex and level (see Terrain3D.castle_tile_info); {} if none.
func _tile_info() -> Dictionary:
	if game == null or not game.hex_map.is_placed(hex):
		return {}
	return Terrain3D.castle_tile_info(Terrain3D.castle_tile_path(game.hex_map.tiles[hex], hash(hex), level))


## Height of the banner pole's foot: the top of the keep (where arrows are shot from).
func _tower_height() -> float:
	return _banner_base.y if _banner_base != Vector3.ZERO else 0.4


static func _model_scene(lvl: int) -> PackedScene:
	var path := MODEL_PATH % clampi(lvl, 1, MAX_MODEL_LEVEL)
	if not _scenes.has(path):
		_scenes[path] = load(path)
	return _scenes[path]


## Vertex-coloured material (the imported one ignores vertex colours); ruins are darkened.
static func _material(alive_look: bool) -> StandardMaterial3D:
	if _live_mat == null:
		_live_mat = StandardMaterial3D.new()
		_live_mat.vertex_color_use_as_albedo = true
		_live_mat.roughness = 0.85
		_ruin_mat = _live_mat.duplicate()
		_ruin_mat.albedo_color = Color(0.45, 0.43, 0.42)
	return _live_mat if alive_look else _ruin_mat


func _rebuild() -> void:
	if _model != null:
		_model.queue_free()
	var m := _material(alive)
	var info := _tile_info()
	if info.has("castle"):
		# Built into its tile: the tile's castle mesh, turned with the tile, from the
		# hex's middle (this node stands at the keep).
		var rot: float = game.hex_map._model_rot(hex)
		var offset := View3D.to3(game.hex_map.hex_center(hex) - position)
		_model = Node3D.new()
		_model.position = offset
		_model.rotation.y = rot
		var mi := MeshInstance3D.new()
		mi.mesh = info["castle"]
		mi.transform = info["castle_xf"]
		mi.material_override = m
		_model.add_child(mi)
		_view.add_child(_model)
		_banner_base = offset + (info.get("banner", Vector3(0, 0.4, 0)) as Vector3).rotated(Vector3.UP, rot)
	else:
		_model = _model_scene(level).instantiate() as Node3D
		_view.add_child(_model)
		for mi in _model.find_children("*", "MeshInstance3D", true, false):
			(mi as MeshInstance3D).material_override = m
		_banner_base = Vector3(0, 0.4, 0)
		for n in _model.find_children("Banner*", "", true, false):
			_banner_base = (n as Node3D).position
	_hp_bar.position = Vector3(0, _banner_base.y + 0.72, 0)
	if not alive:
		return
	# Banner in the owner's colour on top of the keep.
	var pole := Node3D.new()
	pole.position = _banner_base
	_model.add_child(pole)
	View3D.part(pole, View3D.cylinder(0.012, 0.012, 0.5, 4), View3D.mat(Color("5b3a22")), Vector3(0, 0.25, 0))
	View3D.part(pole, View3D.box(Vector3(0.28, 0.16, 0.02)), View3D.mat(color), Vector3(0.14, 0.41, 0))
	if is_home:
		View3D.part(pole, View3D.sphere(0.05, 8), View3D.mat(Color("f2d36b")), Vector3(0, 0.52, 0))
