class_name Improvement
extends Node2D
## A built improvement on a tile. Enemies on their way to a castle stop to wreck any
## improvement they pass; at 0 HP it is destroyed and its effects are gone.

signal destroyed(imp: Improvement)

const RADIUS := 13.0
const BADGES := {
	"church": "Ch", "agriculture": "Ag", "smithy": "Sm", "armorer": "Ar",
	"mine": "Mi", "lumber_camp": "Lc", "reliquary": "Re",
}
const PARCHMENT := Color("e8dcc0")
const INK := Color("2b2118")

var hex := Vector2i.ZERO
var id := ""
var max_hp := Balance.IMPROVEMENT_HP
var hp := Balance.IMPROVEMENT_HP
var alive := true
## Height of the ground it stands on (world units).
var ground := 0.0
var _flash := 0.0
var _view: Node3D
var _meshes: Array[MeshInstance3D] = []
var _flashing := false
static var _flash_mat: StandardMaterial3D
var _hp_bar: HpBar3D


func take_damage(amount: float) -> void:
	if not alive:
		return
	hp = maxf(0.0, hp - amount)
	_flash = 0.12
	if hp <= 0.0:
		alive = false
		destroyed.emit(self)


func repair(fraction: float) -> void:
	hp = minf(max_hp, hp + max_hp * fraction)


func _ready() -> void:
	_view = Node3D.new()
	add_child(_view)
	var model := Terrain3D.building_model(id)
	if model != null:
		model.rotation.y = float(absi(hash(hex)) % 6) * PI / 3.0
		_view.add_child(model)
		_meshes.assign(model.find_children("*", "MeshInstance3D", true, false))
	else:
		# No model for this improvement: a small workshop with its badge.
		var mat := View3D.own_mat(PARCHMENT)
		View3D.part(_view, View3D.box(Vector3(0.34, 0.22, 0.26)), mat, Vector3(0, 0.13, 0))
		View3D.part(_view, View3D.prism(Vector3(0.32, 0.16, 0.4)), View3D.mat(Color("6d4a3a")), Vector3(0, 0.32, 0)).rotation.y = PI * 0.5
		var badge := Label3D.new()
		badge.text = BADGES.get(id, "?")
		badge.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		badge.font_size = 48
		badge.outline_size = 12
		badge.pixel_size = 0.004
		badge.modulate = PARCHMENT
		badge.outline_modulate = INK
		badge.position = Vector3(0, 0.62, 0)
		_view.add_child(badge)
	_hp_bar = HpBar3D.new(0.55)
	_hp_bar.position = Vector3(0, 0.7, 0)
	_view.add_child(_hp_bar)


static func _flash_material() -> StandardMaterial3D:
	if _flash_mat == null:
		_flash_mat = Terrain3D.vertex_color_material().duplicate()
		_flash_mat.emission_enabled = true
		_flash_mat.emission = Color("ff8a6a")
		_flash_mat.emission_energy_multiplier = 0.6
	return _flash_mat


func _process(delta: float) -> void:
	_flash -= delta
	_view.position = View3D.to3(position, ground)
	if (_flash > 0.0) != _flashing:
		_flashing = _flash > 0.0
		for mi in _meshes:
			mi.material_override = _flash_material() if _flashing else Terrain3D.vertex_color_material()
	_hp_bar.set_fraction(hp / max_hp, Color("e0a040"))
