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
var _flash := 0.0
var _view: Node3D
var _mat: StandardMaterial3D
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
	_mat = View3D.own_mat(PARCHMENT)
	# A small workshop: stone base, timber hall, roof.
	View3D.part(_view, View3D.cylinder(0.3, 0.32, 0.06, 6), View3D.mat(Color("8f8676")), Vector3(0, 0.03, 0))
	View3D.part(_view, View3D.box(Vector3(0.34, 0.22, 0.26)), _mat, Vector3(0, 0.17, 0))
	View3D.part(_view, View3D.prism(Vector3(0.32, 0.16, 0.4)), View3D.mat(Color("6d4a3a")), Vector3(0, 0.36, 0)).rotation.y = PI * 0.5
	var badge := Label3D.new()
	badge.text = BADGES.get(id, "?")
	badge.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	badge.no_depth_test = true
	badge.font_size = 48
	badge.outline_size = 12
	badge.pixel_size = 0.004
	badge.modulate = PARCHMENT
	badge.outline_modulate = INK
	badge.position = Vector3(0, 0.62, 0)
	_view.add_child(badge)
	_hp_bar = HpBar3D.new(0.55)
	_hp_bar.position = Vector3(0, 0.85, 0)
	_view.add_child(_hp_bar)


func _process(delta: float) -> void:
	_flash -= delta
	_view.position = View3D.to3(position)
	_mat.albedo_color = PARCHMENT.lerp(Color("ff8a6a"), 0.6) if _flash > 0.0 else PARCHMENT
	_hp_bar.set_fraction(hp / max_hp, Color("e0a040"))
