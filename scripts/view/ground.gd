class_name Ground
extends RefCounted
## The ground surface of hand-made models, as height grids: buildings and soldiers stand
## on it. Also strips the props (trees, rocks, grass) from where a building goes.
## Everything is in the model's own space, in world units (a hex is one unit across).

## Samples per side of a grid covering [-EXTENT, EXTENT] on X and Z.
const N := 41
const EXTENT := 1.0
const CELL := EXTENT * 2.0 / (N - 1)

## scene path -> PackedFloat32Array (N * N heights, row = z)
static var _grids: Dictionary = {}
## [scene path, spots] -> ArrayMesh with the props under those spots removed
static var _cleared: Dictionary = {}


## The top surface of the scene's ground meshes (those whose names don't end in one of
## `skip_suffixes`). Cached per scene; an empty array if the scene can't be loaded.
static func grid(path: String, skip_suffixes: Array) -> PackedFloat32Array:
	if _grids.has(path):
		return _grids[path]
	var out := PackedFloat32Array()
	if ResourceLoader.exists(path):
		var root := (load(path) as PackedScene).instantiate() as Node3D
		var meshes: Array[MeshInstance3D] = []
		for n in root.find_children("*", "MeshInstance3D", true, false):
			var skip := false
			for s in skip_suffixes:
				if String(n.name).ends_with(s):
					skip = true
			if not skip:
				meshes.append(n)
		out = _rasterize(root, meshes)
		root.free()
	_grids[path] = out
	return out


## Height at `local` (X, Z in the model's space); 0 off the grid or for an empty grid.
static func sample(g: PackedFloat32Array, local: Vector2) -> float:
	if g.is_empty():
		return 0.0
	var fx := (local.x + EXTENT) / CELL
	var fz := (local.y + EXTENT) / CELL
	if fx < 0.0 or fz < 0.0 or fx > N - 1 or fz > N - 1:
		return 0.0
	var x0 := mini(int(fx), N - 2)
	var z0 := mini(int(fz), N - 2)
	var tx := fx - x0
	var tz := fz - z0
	var a := lerpf(g[z0 * N + x0], g[z0 * N + x0 + 1], tx)
	var b := lerpf(g[(z0 + 1) * N + x0], g[(z0 + 1) * N + x0 + 1], tx)
	return lerpf(a, b, tz)


static func _rasterize(root: Node3D, meshes: Array[MeshInstance3D]) -> PackedFloat32Array:
	var g := PackedFloat32Array()
	g.resize(N * N)
	g.fill(-INF)
	for mi in meshes:
		var xf := _relative(mi, root)
		for s in mi.mesh.get_surface_count():
			var arrays := mi.mesh.surface_get_arrays(s)
			var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
			var count := idx.size() if not idx.is_empty() else verts.size()
			for t in range(0, count - 2, 3):
				var a := xf * verts[idx[t] if not idx.is_empty() else t]
				var b := xf * verts[idx[t + 1] if not idx.is_empty() else t + 1]
				var c := xf * verts[idx[t + 2] if not idx.is_empty() else t + 2]
				_tri(g, a, b, c)
	for i in g.size():
		if g[i] == -INF:
			g[i] = 0.0
	return g


## Raises every grid point under the triangle (seen from above) to its surface.
static func _tri(g: PackedFloat32Array, a: Vector3, b: Vector3, c: Vector3) -> void:
	var d := (b.z - c.z) * (a.x - c.x) + (c.x - b.x) * (a.z - c.z)
	if absf(d) < 1e-9:
		return
	var x0 := maxi(0, ceili((minf(a.x, minf(b.x, c.x)) + EXTENT) / CELL))
	var x1 := mini(N - 1, floori((maxf(a.x, maxf(b.x, c.x)) + EXTENT) / CELL))
	var z0 := maxi(0, ceili((minf(a.z, minf(b.z, c.z)) + EXTENT) / CELL))
	var z1 := mini(N - 1, floori((maxf(a.z, maxf(b.z, c.z)) + EXTENT) / CELL))
	for z in range(z0, z1 + 1):
		var pz := z * CELL - EXTENT
		for x in range(x0, x1 + 1):
			var px := x * CELL - EXTENT
			var w1 := ((b.z - c.z) * (px - c.x) + (c.x - b.x) * (pz - c.z)) / d
			var w2 := ((c.z - a.z) * (px - c.x) + (a.x - c.x) * (pz - c.z)) / d
			var w3 := 1.0 - w1 - w2
			if w1 < -1e-5 or w2 < -1e-5 or w3 < -1e-5:
				continue
			var y := w1 * a.y + w2 * b.y + w3 * c.y
			if y > g[z * N + x]:
				g[z * N + x] = y


static func _relative(node: Node3D, root: Node3D) -> Transform3D:
	var xf := Transform3D.IDENTITY
	var n: Node = node
	while n != null and n != root:
		if n is Node3D:
			xf = (n as Node3D).transform * xf
		n = n.get_parent()
	return xf


# --- Clearing props ------------------------------------------------------------

## A copy of the props mesh without the props standing under any of `spots`
## (Vector3(x, z, radius) in the mesh's space). Each prop is a connected piece of the
## mesh; a piece goes if the middle of its footprint is inside a spot.
static func cleared_props(key: String, mesh: Mesh, spots: Array) -> Mesh:
	var cache_key := [key, spots]
	if _cleared.has(cache_key):
		return _cleared[cache_key]
	var out := ArrayMesh.new()
	for s in mesh.get_surface_count():
		var arrays := mesh.surface_get_arrays(s)
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
		if idx.is_empty():
			idx.resize(verts.size())
			for i in verts.size():
				idx[i] = i
		var piece := _pieces(verts, idx)
		# Footprint of each piece (by its root vertex), from above.
		var lo := {}
		var hi := {}
		for v in verts.size():
			var r: int = piece[v]
			var p := Vector2(verts[v].x, verts[v].z)
			lo[r] = p if not lo.has(r) else (lo[r] as Vector2).min(p)
			hi[r] = p if not hi.has(r) else (hi[r] as Vector2).max(p)
		var gone := {}
		for r in lo:
			var mid: Vector2 = (lo[r] + hi[r]) * 0.5
			for spot in spots:
				if mid.distance_to(Vector2(spot.x, spot.y)) < spot.z:
					gone[r] = true
		var kept := PackedInt32Array()
		for t in range(0, idx.size() - 2, 3):
			if not gone.has(piece[idx[t]]):
				kept.append(idx[t])
				kept.append(idx[t + 1])
				kept.append(idx[t + 2])
		if kept.is_empty():
			continue
		arrays[Mesh.ARRAY_INDEX] = kept
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	_cleared[cache_key] = out
	return out


## Connected pieces of a triangle mesh: vertex -> the root vertex of its piece. Vertices
## at the same spot count as joined (flat shading splits them).
static func _pieces(verts: PackedVector3Array, idx: PackedInt32Array) -> PackedInt32Array:
	var parent := PackedInt32Array()
	parent.resize(verts.size())
	for i in verts.size():
		parent[i] = i
	var first_at := {}
	for i in verts.size():
		var k := Vector3i((verts[i] * 2000.0).round())
		if first_at.has(k):
			_join(parent, i, first_at[k])
		else:
			first_at[k] = i
	for t in range(0, idx.size() - 2, 3):
		_join(parent, idx[t], idx[t + 1])
		_join(parent, idx[t], idx[t + 2])
	for i in verts.size():
		parent[i] = _find(parent, i)
	return parent


static func _find(parent: PackedInt32Array, i: int) -> int:
	while parent[i] != i:
		parent[i] = parent[parent[i]]
		i = parent[i]
	return i


static func _join(parent: PackedInt32Array, a: int, b: int) -> void:
	var ra := _find(parent, a)
	var rb := _find(parent, b)
	if ra != rb:
		parent[ra] = rb
