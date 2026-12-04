class_name HpBar3D
extends Node3D
## A health bar that always faces the camera. Hidden while full unless `always_show`.

var width := 0.5
var always_show := false

var _fill_mesh := QuadMesh.new()
var _fill_mat := View3D.own_mat(Color("6fd86f"), true)
var _bg: MeshInstance3D
var _fill: MeshInstance3D


func _init(w := 0.5, show_full := false) -> void:
	width = w
	always_show = show_full
	var bg_mesh := QuadMesh.new()
	bg_mesh.size = Vector2(width + 0.04, 0.09)
	var bg_mat := View3D.own_mat(Color(0, 0, 0, 0.65), true)
	_billboard(bg_mat, 1)
	_billboard(_fill_mat, 2)
	_bg = _quad(bg_mesh, bg_mat)
	_fill = _quad(_fill_mesh, _fill_mat)
	set_fraction(1.0, Color("6fd86f"))


var _shown_f := -1.0
var _shown_color := Color.TRANSPARENT


func set_fraction(f: float, color: Color) -> void:
	f = clampf(f, 0.0, 1.0)
	visible = always_show or f < 1.0
	# Resizing the quad rebuilds its mesh: only do it when something changed.
	if f == _shown_f and color == _shown_color:
		return
	_shown_f = f
	_shown_color = color
	_fill_mesh.size = Vector2(width * f, 0.05)
	# Billboarded meshes are offset in camera space: left-align, nudge toward the camera.
	_fill_mesh.center_offset = Vector3(-width * (1.0 - f) * 0.5, 0, 0.01)
	_fill_mat.albedo_color = color


## Drawn on top of the scene, fill after background.
func _billboard(m: StandardMaterial3D, priority: int) -> void:
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.no_depth_test = true
	m.render_priority = priority


func _quad(mesh: QuadMesh, m: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	return mi
