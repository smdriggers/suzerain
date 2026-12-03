class_name View3D
extends RefCounted
## Shared helpers for the 3D view. Game logic stays in 2D map coordinates (pixels,
## y down); the 3D view mirrors it on the ground plane: map (x, y) -> world (x, h, y) * SCALE.
## One hex (Balance.HEX_SIZE px) is one world unit.

const SCALE := 1.0 / Balance.HEX_SIZE

static var _materials: Dictionary = {}
static var _meshes: Dictionary = {}


static func to3(p: Vector2, height := 0.0) -> Vector3:
	return Vector3(p.x * SCALE, height, p.y * SCALE)


static func to2(v: Vector3) -> Vector2:
	return Vector2(v.x, v.z) / SCALE


## Yaw that turns a node's local +X toward the 2D direction `dir`.
static func yaw(dir: Vector2) -> float:
	return -atan2(dir.y, dir.x)


# --- Materials ---------------------------------------------------------------

## A shared material per colour/style. Don't modify the result; use `own_mat` for that.
static func mat(color: Color, unshaded := false, emissive := false) -> StandardMaterial3D:
	var key := [color.to_html(), unshaded, emissive]
	if not _materials.has(key):
		_materials[key] = own_mat(color, unshaded, emissive)
	return _materials[key]


## A fresh material the caller may change (flash, fade).
static func own_mat(color: Color, unshaded := false, emissive := false) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = 0.9
	if color.a < 1.0:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	if unshaded:
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	if emissive:
		m.emission_enabled = true
		m.emission = color
		m.emission_energy_multiplier = 2.0
	return m


# --- Meshes ------------------------------------------------------------------

static func _cached(key: String, build: Callable) -> Mesh:
	if not _meshes.has(key):
		_meshes[key] = build.call()
	return _meshes[key]


static func box(size: Vector3) -> Mesh:
	return _cached("box%s" % size, func():
		var m := BoxMesh.new()
		m.size = size
		return m)


## A cylinder (top_r 0 = cone). Few sides keeps the low-poly look.
static func cylinder(top_r: float, bottom_r: float, height: float, sides := 8) -> Mesh:
	return _cached("cyl%s/%s/%s/%d" % [top_r, bottom_r, height, sides], func():
		var m := CylinderMesh.new()
		m.top_radius = top_r
		m.bottom_radius = bottom_r
		m.height = height
		m.radial_segments = sides
		m.rings = 1
		return m)


static func sphere(radius: float, segments := 8) -> Mesh:
	return _cached("sph%s/%d" % [radius, segments], func():
		var m := SphereMesh.new()
		m.radius = radius
		m.height = radius * 2.0
		m.radial_segments = segments
		m.rings = maxi(3, segments / 2)
		return m)


static func capsule(radius: float, height: float) -> Mesh:
	return _cached("cap%s/%s" % [radius, height], func():
		var m := CapsuleMesh.new()
		m.radius = radius
		m.height = height
		m.radial_segments = 8
		m.rings = 2
		return m)


## A roof: triangular prism, ridge along local X.
static func prism(size: Vector3) -> Mesh:
	return _cached("prism%s" % size, func():
		var m := PrismMesh.new()
		m.size = size
		return m)


static func torus(inner: float, outer: float) -> Mesh:
	return _cached("torus%s/%s" % [inner, outer], func():
		var m := TorusMesh.new()
		m.inner_radius = inner
		m.outer_radius = outer
		m.rings = 24
		m.ring_segments = 6
		return m)


## A pointy-top hex prism matching HexCoord.corners: top face at y = 0, `depth` below.
static func hex_prism(radius: float, depth: float) -> Mesh:
	return _cached("hex%s/%s" % [radius, depth], func():
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var c := HexCoord.corners(radius)
		for i in 6:
			var a := Vector3(c[i].x, 0, c[i].y)
			var b := Vector3(c[(i + 1) % 6].x, 0, c[(i + 1) % 6].y)
			# Top, wound clockwise seen from above (Godot's front face).
			st.add_vertex(Vector3.ZERO)
			st.add_vertex(a)
			st.add_vertex(b)
			# Side, facing outward.
			var a2 := a + Vector3.DOWN * depth
			var b2 := b + Vector3.DOWN * depth
			st.add_vertex(a)
			st.add_vertex(b2)
			st.add_vertex(b)
			st.add_vertex(a)
			st.add_vertex(a2)
			st.add_vertex(b2)
		st.generate_normals()
		return st.commit())


## A flat hexagonal ring between two radii, lying at y = 0 (for borders and highlights).
static func hex_ring(outer: float, inner: float) -> Mesh:
	return _cached("ring%s/%s" % [outer, inner], func():
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var o := HexCoord.corners(outer)
		var n := HexCoord.corners(inner)
		for i in 6:
			var j := (i + 1) % 6
			var oa := Vector3(o[i].x, 0, o[i].y)
			var ob := Vector3(o[j].x, 0, o[j].y)
			var ia := Vector3(n[i].x, 0, n[i].y)
			var ib := Vector3(n[j].x, 0, n[j].y)
			st.add_vertex(oa)
			st.add_vertex(ob)
			st.add_vertex(ib)
			st.add_vertex(oa)
			st.add_vertex(ib)
			st.add_vertex(ia)
		st.generate_normals()
		return st.commit())


# --- Node helpers ------------------------------------------------------------

static func part(parent: Node3D, mesh: Mesh, material: Material, pos := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = material
	mi.position = pos
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	parent.add_child(mi)
	return mi


## A thin bar (a MeshInstance3D holding a unit box) stretched from `a` to `b` in world space.
static func stretch_line(line: MeshInstance3D, a: Vector3, b: Vector3, width := 0.03) -> void:
	var d := b - a
	var length := d.length()
	if length < 0.001:
		line.visible = false
		return
	line.visible = true
	var basis := Basis.looking_at(d / length, Vector3.UP if absf(d.normalized().y) < 0.99 else Vector3.RIGHT)
	# Scale the box along its own axes (Basis.scaled would scale along the world axes).
	line.global_transform = Transform3D(Basis(basis.x * width, basis.y * width, basis.z * length), (a + b) * 0.5)


static func new_line(parent: Node, color: Color) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = box(Vector3.ONE)
	mi.material_override = mat(color, true)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.top_level = true
	mi.visible = false
	parent.add_child(mi)
	return mi
