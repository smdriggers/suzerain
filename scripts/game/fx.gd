class_name Fx
extends Node3D
## Short-lived 3D effects: hit sparks, death puffs, castle-fall rings. Placed in world space.

enum Kind { SPARK, PUFF, RING }

var kind: int = Kind.PUFF
var color := Color.WHITE
var life := 0.4
var _t := 0.0
var _mat: StandardMaterial3D
var _parts: Array[MeshInstance3D] = []
var _dirs: Array[Vector3] = []


func _ready() -> void:
	match kind:
		Kind.SPARK:
			# Shared material: sparks shrink away instead of fading (a fresh material per
			# hit was the slowest part of a big fight).
			_mat = View3D.mat(Color(1, 0.95, 0.7), true, true)
			for i in 5:
				var d := Vector3(randf_range(-1, 1), randf_range(0.3, 1.2), randf_range(-1, 1)).normalized()
				_dirs.append(d)
				_parts.append(View3D.part(self, View3D.box(Vector3(0.03, 0.03, 0.03)), _mat))
		Kind.PUFF:
			_mat = View3D.mat(Color(color, 0.3), true)
			_parts.append(View3D.part(self, View3D.sphere(0.2, 8), _mat))
		Kind.RING:
			_mat = View3D.own_mat(Color(1, 0.6, 0.3), true)
			_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			_parts.append(View3D.part(self, View3D.torus(0.9, 1.0), _mat))
	for p in _parts:
		p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_step(0.0)


func _process(delta: float) -> void:
	_t += delta
	if _t >= life:
		queue_free()
	else:
		_step(_t / life)


func _step(k: float) -> void:
	match kind:
		Kind.SPARK:
			for i in _parts.size():
				_parts[i].position = _dirs[i] * (0.05 + 0.3 * k)
				_parts[i].scale = Vector3.ONE * (1.0 - k)
		Kind.PUFF:
			_parts[0].scale = Vector3.ONE * (0.6 + 1.4 * k) * (1.0 - k * k * k)
			_parts[0].position.y = 0.3 * k
		Kind.RING:
			_parts[0].scale = Vector3(0.3 + 1.6 * k, 1.0, 0.3 + 1.6 * k)
			_mat.albedo_color.a = 1.0 - k
