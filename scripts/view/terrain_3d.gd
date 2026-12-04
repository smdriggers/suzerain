class_name Terrain3D
extends RefCounted
## Placeholder low-poly 3D decoration for each terrain type, in world units (a hex has
## radius 1). Laid out from a seed so neighbouring tiles don't look identical.

## Hand-made tile models (exported from art/*.blend): res://assets/models/tiles/<name>_NN.glb,
## NN = 01..VARIANTS. Terrain without models falls back to the primitive decoration below.
const MODEL_NAMES := {
	Terrain.Type.PLAINS: "plains",
	Terrain.Type.WOODS: "forest",
	Terrain.Type.HILLS: "hills",
	Terrain.Type.MOUNTAINS: "mountains",
}
const VARIANTS := 12
const MODEL_DIR := "res://assets/models/tiles/"

const TRUNK := Color("5b3a22")

## PackedScene per path; null when the file doesn't exist.
static var _scenes: Dictionary = {}
static var _vertex_color_mat: StandardMaterial3D


## Hand-made buildings (art/buildings.blend): improvements by id, and the building each
## tile level adds by terrain (level_<terrain>_<level>).
const BUILDING_DIR := "res://assets/models/buildings/"


## An instance of a building model, vertex-coloured; null if there's no such file.
static func building_model(file_name: String) -> Node3D:
	var path := BUILDING_DIR + file_name + ".glb"
	if not _scenes.has(path):
		_scenes[path] = load(path) if ResourceLoader.exists(path) else null
	var scene: PackedScene = _scenes[path]
	if scene == null:
		return null
	var node := scene.instantiate() as Node3D
	for mi in node.find_children("*", "MeshInstance3D", true, false):
		(mi as MeshInstance3D).material_override = vertex_color_material()
	return node


## The building a tile gains at `level` (2 or 3) for its terrain.
static func level_model(type: int, level: int) -> Node3D:
	return building_model("level_%s_%d" % [MODEL_NAMES.get(type, ""), level])


static func vertex_color_material() -> StandardMaterial3D:
	if _vertex_color_mat == null:
		_vertex_color_mat = StandardMaterial3D.new()
		_vertex_color_mat.vertex_color_use_as_albedo = true
		_vertex_color_mat.roughness = 0.85
	return _vertex_color_mat


## Tiles with a castle built into them (art/castle_tiles.blend), one per tile variant and
## castle level: res://assets/models/castle_tiles/<name>_NN_L.glb. Each holds the tile's
## ground and props, a "*_Castle" mesh, a "Banner*" node (top of the keep) and a "Site*"
## node (the keep's foot, where the castle stands in the game).
const CASTLE_TILE_DIR := "res://assets/models/castle_tiles/"

## path -> {"castle": Mesh, "banner": Vector3, "site": Vector3}, or {} if missing.
static var _castle_info: Dictionary = {}


## The castle tile for a terrain, seed and castle level; "" if there isn't one.
static func castle_tile_path(type: int, seed_value: int, level: int) -> String:
	var path := "%s%s_%02d_%d.glb" % [CASTLE_TILE_DIR, MODEL_NAMES.get(type, ""), absi(seed_value) % VARIANTS + 1, clampi(level, 1, 3)]
	return path if ResourceLoader.exists(path) else ""


## The castle mesh and the banner and site points of a castle tile, in the tile's space.
static func castle_tile_info(path: String) -> Dictionary:
	if _castle_info.has(path):
		return _castle_info[path]
	var info := {}
	if path != "":
		var root := (load(path) as PackedScene).instantiate() as Node3D
		for n in root.find_children("*", "", true, false):
			var xf := _relative(n as Node3D, root)
			if n is MeshInstance3D and String(n.name).ends_with("_Castle"):
				info["castle"] = (n as MeshInstance3D).mesh
				info["castle_xf"] = xf
			elif String(n.name).begins_with("Banner"):
				info["banner"] = xf.origin
			elif String(n.name).begins_with("Site"):
				info["site"] = xf.origin
		root.free()
	_castle_info[path] = info
	return info


static func _relative(node: Node3D, root: Node3D) -> Transform3D:
	var xf := Transform3D.IDENTITY
	var n: Node = node
	while n != null and n != root:
		if n is Node3D:
			xf = (n as Node3D).transform * xf
		n = n.get_parent()
	return xf


## An instance of a castle tile without its castle (the Castle node draws that).
static func castle_tile_model(path: String) -> Node3D:
	if not _scenes.has(path):
		_scenes[path] = load(path)
	var node := (_scenes[path] as PackedScene).instantiate() as Node3D
	for n in node.find_children("*_Castle", "", true, false):
		n.free()
	for mi in node.find_children("*", "MeshInstance3D", true, false):
		(mi as MeshInstance3D).material_override = vertex_color_material()
	return node


## Decided (Dec 3): upgraded land changes the whole tile: farmland spreads over plains,
## mines open in hills and mountains, villages grow in woods. One model per tile variant
## and level: res://assets/models/level_tiles/<name>_NN_L.glb (L = 2 or 3), made from
## the variant in art/<terrain>_tiles.blend with the same ground.
const LEVEL_TILE_DIR := "res://assets/models/level_tiles/"


## The model file for a terrain, seed and land level (it may not exist). Levels above 1
## use the upgraded tile when there is one.
static func tile_path(type: int, seed_value: int, level := 1) -> String:
	var variant := absi(seed_value) % VARIANTS + 1
	if level >= 2:
		var upgraded := "%s%s_%02d_%d.glb" % [LEVEL_TILE_DIR, MODEL_NAMES.get(type, ""), variant, mini(level, 3)]
		if ResourceLoader.exists(upgraded):
			return upgraded
	return "%s%s_%02d.glb" % [MODEL_DIR, MODEL_NAMES.get(type, ""), variant]


## Whether the terrain's tiles show land levels themselves (no level buildings needed).
static func has_level_tiles(type: int, seed_value: int) -> bool:
	return tile_path(type, seed_value, 2).begins_with(LEVEL_TILE_DIR)


## An instance of one of the terrain's tile models, chosen by `seed_value` and land
## `level`; null if the terrain has no models yet.
static func tile_model(type: int, seed_value: int, level := 1) -> Node3D:
	var path := tile_path(type, seed_value, level)
	if not _scenes.has(path):
		_scenes[path] = load(path) if ResourceLoader.exists(path) else null
	var scene: PackedScene = _scenes[path]
	if scene == null:
		return null
	var node := scene.instantiate() as Node3D
	# The tiles are coloured with vertex colours; the imported material ignores them.
	for mi in node.find_children("*", "MeshInstance3D", true, false):
		(mi as MeshInstance3D).material_override = vertex_color_material()
	return node
const SNOW := Color("eef2f5")
const WALL := Color("e8dcc0")
const ROOF := Color("b0502e")


static func decorate(parent: Node3D, type: int, seed_value: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var base: Color = Terrain.COLORS[type]
	match type:
		Terrain.Type.PLAINS:
			var tuft := View3D.mat(base.darkened(0.3))
			for i in 6:
				var p := Vector3(rng.randf_range(-0.55, 0.55), 0.05, rng.randf_range(-0.45, 0.45))
				View3D.part(parent, View3D.cylinder(0.0, 0.05, 0.1, 4), tuft, p)
			if rng.randf() < 0.6:
				var p := Vector3(rng.randf_range(-0.4, 0.4), 0.04, rng.randf_range(-0.3, 0.3))
				View3D.part(parent, View3D.sphere(0.05, 6), View3D.mat(Color("f4e9a8")), p)
		Terrain.Type.HILLS:
			var spots := [Vector3(-0.25, 0, 0.2), Vector3(0.25, 0, -0.1), Vector3(rng.randf_range(-0.15, 0.15), 0, rng.randf_range(-0.45, -0.3))]
			for i in 2 + rng.randi() % 2:
				var r := rng.randf_range(0.25, 0.32)
				var hill := View3D.part(parent, View3D.sphere(r, 10), View3D.mat(base.darkened(0.12)), spots[i])
				hill.scale = Vector3(1.0, 0.5, 0.85)
		Terrain.Type.WOODS:
			var spots := [Vector3(-0.3, 0, 0.2), Vector3(0.28, 0, 0.25), Vector3(-0.05, 0, -0.25), Vector3(0.35, 0, -0.2), Vector3(-0.4, 0, -0.15)]
			var leaf := View3D.mat(base.darkened(0.2))
			var leaf_top := View3D.mat(base.lightened(0.1))
			var trunk := View3D.mat(TRUNK)
			for i in 4 + rng.randi() % 2:
				var p: Vector3 = spots[i] + Vector3(rng.randf_range(-0.07, 0.07), 0, rng.randf_range(-0.07, 0.07))
				var h := rng.randf_range(0.85, 1.15)
				View3D.part(parent, View3D.cylinder(0.035, 0.045, 0.16, 5), trunk, p + Vector3(0, 0.08, 0))
				var low := View3D.part(parent, View3D.cylinder(0.0, 0.2, 0.32, 6), leaf, p + Vector3(0, 0.3 * h, 0))
				low.scale = Vector3.ONE * h
				var high := View3D.part(parent, View3D.cylinder(0.0, 0.14, 0.24, 6), leaf_top, p + Vector3(0, 0.46 * h, 0))
				high.scale = Vector3.ONE * h
		Terrain.Type.MOUNTAINS:
			_peak(parent, Vector3(-0.15, 0, 0.12), 0.5, 0.95, base.darkened(0.2))
			_peak(parent, Vector3(0.32, 0, 0.22), 0.36, 0.62, base.darkened(0.05))
			if rng.randf() < 0.5:
				_peak(parent, Vector3(0.1, 0, -0.35), 0.3, 0.5, base.darkened(0.12))


static func _peak(parent: Node3D, foot: Vector3, r: float, h: float, col: Color) -> void:
	View3D.part(parent, View3D.cylinder(0.0, r, h, 6), View3D.mat(col), foot + Vector3(0, h * 0.5, 0))
	var cap := 0.32
	View3D.part(parent, View3D.cylinder(0.0, r * cap * 1.04, h * cap, 6), View3D.mat(SNOW), foot + Vector3(0, h * (1.0 - cap * 0.5), 0))


## A cottage sitting on the ground at `p`, turned by `turn` radians.
static func house(parent: Node3D, p: Vector3, turn: float) -> void:
	var root := Node3D.new()
	root.position = p
	root.rotation.y = turn
	parent.add_child(root)
	View3D.part(root, View3D.box(Vector3(0.26, 0.16, 0.2)), View3D.mat(WALL), Vector3(0, 0.08, 0))
	View3D.part(root, View3D.prism(Vector3(0.24, 0.13, 0.32)), View3D.mat(ROOF), Vector3(0, 0.225, 0)).rotation.y = PI * 0.5
	View3D.part(root, View3D.box(Vector3(0.05, 0.09, 0.01)), View3D.mat(Color("2b2118")), Vector3(0, 0.045, 0.101))
