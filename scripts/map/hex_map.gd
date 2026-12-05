class_name HexMap
extends Node2D
## Placed tiles, ownership, pathfinding, and the placeholder 3D board.
## Terrain is tracked per hex; units move fluidly, using the hex graph only to route around mountains.

enum Hover { NONE, NEUTRAL, VALID, INVALID }

const NO_OWNER := -1
const PLAYER := 0
const HOME := Vector2i.ZERO

const FOG_COLOR := Color("1c1f26")
const EDGE_FOG_COLOR := Color("2c2026")
const PLAYABLE_COLOR := Color("3a4152")
## 3D board: tile thickness, how far fog sits below explored land, and how high
## borders and highlights float above a tile (all in world units; a hex is 1 across).
const TILE_DEPTH := 0.3
const FOG_DROP := 0.06
const RING_HEIGHT := 0.03
const HOVER_COLORS := {
	Hover.NEUTRAL: Color(1, 1, 1, 0.5),
	Hover.VALID: Color("7ee07a"),
	Hover.INVALID: Color("e05a4a"),
}

var hex_size: float = Balance.HEX_SIZE
var map_radius: int = Balance.MAP_RADIUS

## Vector2i -> int (Terrain.Type)
var tiles: Dictionary = {}
## Vector2i -> int (owner id: NO_OWNER, PLAYER, or a lord id)
var owners: Dictionary = {}
## owner id -> Color
var owner_colors: Dictionary = {}
## Vector2i -> tile level (absent = 1). Raised with gold or upgrade cards; kept when
## the tile changes hands.
var levels: Dictionary = {}
## Vector2i -> castle level for hexes with a castle on them; their tile is drawn as bare
## ground and the castle's own ground (its motte) counts as the ground there.
var castle_hexes: Dictionary = {}
## Vector2i -> true for tiles with an improvement: the props under it are cleared.
var improved: Dictionary = {}

var hover_hex := Vector2i.ZERO
var hover_state: int = Hover.NONE
var selected_hex := Vector2i.ZERO
var has_selection := false

var _astar := AStar2D.new()
## The same graph with only explored, open hexes enabled: for soldiers who may not
## enter the fog (your troops, and enemies once they've stepped out of it).
var _astar_explored := AStar2D.new()
var _ids: Dictionary = {}

var _view: Node3D
var _view_sig := 0
## Vector2i -> Node3D for that hex, and the state it was last built from.
var _hex_nodes: Dictionary = {}
var _hex_keys: Dictionary = {}
## [hex, model, castle] -> building_spots result.
var _spots: Dictionary = {}
var _hover_ring: MeshInstance3D
var _select_ring: MeshInstance3D
## Hexes the tutorial is pointing at, and the gold rings that mark them.
var _marked: Array = []
var _mark_rings: Array[MeshInstance3D] = []
const MARK_COLOR := Color("f2d36b")


func _init() -> void:
	var hexes := HexCoord.in_radius(HOME, map_radius)
	for i in hexes.size():
		_ids[hexes[i]] = i
		_astar.add_point(i, HexCoord.to_pixel(hexes[i], hex_size))
		_astar_explored.add_point(i, HexCoord.to_pixel(hexes[i], hex_size))
		_astar_explored.set_point_disabled(i, true)
	for h in hexes:
		for n in HexCoord.neighbors(h):
			if _ids.has(n):
				_astar.connect_points(_ids[h], _ids[n])
				_astar_explored.connect_points(_ids[h], _ids[n])


# --- Queries -----------------------------------------------------------------

func is_in_bounds(hex: Vector2i) -> bool:
	return HexCoord.distance(HOME, hex) <= map_radius


func is_placed(hex: Vector2i) -> bool:
	return tiles.has(hex)


## Terrain of a placed tile, or -1 for fog.
func terrain_at(hex: Vector2i) -> int:
	return tiles.get(hex, -1)


func owner_of(hex: Vector2i) -> int:
	return owners.get(hex, NO_OWNER)


## True if `id` owns a tile within `max_dist` hexes of `hex` (or `hex` itself).
func near_land_of(hex: Vector2i, id: int, max_dist: int) -> bool:
	if owner_of(hex) == id:
		return true
	for h in HexCoord.in_radius(hex, max_dist):
		if owner_of(h) == id:
			return true
	return false


func tiles_owned_by(id: int) -> Array:
	var result: Array = []
	for hex in owners:
		if owners[hex] == id:
			result.append(hex)
	return result


func hex_center(hex: Vector2i) -> Vector2:
	return HexCoord.to_pixel(hex, hex_size)


func hex_at(pos: Vector2) -> Vector2i:
	return HexCoord.from_pixel(pos, hex_size)


## A land tile can go on any open, in-bounds hex touching at least one placed tile.
func can_place(hex: Vector2i) -> bool:
	if is_placed(hex) or not is_in_bounds(hex):
		return false
	for n in HexCoord.neighbors(hex):
		if is_placed(n):
			return true
	return false


## Fog is open ground for enemies marching in from the edge. `explored_only` (decided
## Dec 4) is for everyone else: your troops never enter the fog, and an enemy that has
## stepped onto explored land can't go back into it.
func is_passable_hex(hex: Vector2i, explored_only := false) -> bool:
	if not is_in_bounds(hex):
		return false
	if not tiles.has(hex):
		return not explored_only
	return Terrain.is_passable(tiles[hex])


func is_passable_at(pos: Vector2, explored_only := false) -> bool:
	return is_passable_hex(hex_at(pos), explored_only)


## The centre of the nearest passable hex to `pos` (within 3 hexes), or INF if none.
func nearest_open_center(pos: Vector2, explored_only := false) -> Vector2:
	var best := Vector2.INF
	for h in HexCoord.in_radius(hex_at(pos), 3):
		if is_passable_hex(h, explored_only) and pos.distance_to(hex_center(h)) < pos.distance_to(best):
			best = hex_center(h)
	return best


func segment_passable(a: Vector2, b: Vector2, explored_only := false) -> bool:
	var steps := maxi(1, ceili(a.distance_to(b) / (hex_size * 0.25)))
	for i in steps + 1:
		if not is_passable_at(a.lerp(b, float(i) / steps), explored_only):
			return false
	return true


## Waypoints from `from` to `to` through passable hexes; empty if unreachable.
func find_path(from: Vector2, to: Vector2, explored_only := false) -> PackedVector2Array:
	var a := hex_at(from)
	var b := hex_at(to)
	if not _ids.has(a) or not _ids.has(b):
		return PackedVector2Array()
	var ia: int = _ids[a]
	var ib: int = _ids[b]
	var graph := _astar_explored if explored_only else _astar
	if graph.is_point_disabled(ia) or graph.is_point_disabled(ib):
		return PackedVector2Array()
	var path := graph.get_point_path(ia, ib)
	if not path.is_empty():
		path.append(to)
	return path


# --- Mutation ----------------------------------------------------------------

func place_tile(hex: Vector2i, terrain: int, tile_owner: int = NO_OWNER) -> void:
	tiles[hex] = terrain
	owners[hex] = tile_owner
	if _ids.has(hex):
		_astar.set_point_disabled(_ids[hex], not Terrain.is_passable(terrain))
		_astar_explored.set_point_disabled(_ids[hex], not Terrain.is_passable(terrain))


func set_tile_owner(hex: Vector2i, id: int) -> void:
	owners[hex] = id


func set_hover(hex: Vector2i, state: int) -> void:
	if hex == hover_hex and state == hover_state:
		return
	hover_hex = hex
	hover_state = state


func set_selected(hex: Vector2i, on: bool) -> void:
	selected_hex = hex
	has_selection = on


## Gold pulsing rings on these hexes (the tutorial's pointers); [] clears them.
func set_marked(hexes: Array) -> void:
	_marked = hexes


# --- Rendering (3D) ----------------------------------------------------------

func level_of(hex: Vector2i) -> int:
	return levels.get(hex, 1)


## Rebuilds the 3D look of any hex whose state changed since the last frame.
func _process(_delta: float) -> void:
	if _view == null:
		_build_view()
	var sig := [tiles, owners, levels, owner_colors, castle_hexes, improved].hash()
	if sig != _view_sig:
		_view_sig = sig
		for hex in HexCoord.in_radius(HOME, map_radius):
			var key := _hex_key(hex)
			if _hex_keys.get(hex) != key:
				_hex_keys[hex] = key
				_rebuild_hex(hex)
	_hover_ring.visible = hover_state != Hover.NONE and is_in_bounds(hover_hex)
	if _hover_ring.visible:
		_hover_ring.position = View3D.to3(hex_center(hover_hex), RING_HEIGHT * 2.0)
		_hover_ring.material_override = View3D.mat(HOVER_COLORS[hover_state], true)
	_select_ring.visible = has_selection
	if has_selection:
		_select_ring.position = View3D.to3(hex_center(selected_hex), RING_HEIGHT * 3.0)
	_place_mark_rings()


func _place_mark_rings() -> void:
	while _mark_rings.size() < _marked.size():
		var r := View3D.part(_view, View3D.hex_ring(0.9, 0.76), View3D.mat(MARK_COLOR, true))
		r.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_mark_rings.append(r)
	var pulse := 0.88 + 0.08 * sin(Time.get_ticks_msec() * 0.006)
	for i in _mark_rings.size():
		var r := _mark_rings[i]
		r.visible = i < _marked.size()
		if r.visible:
			var hex: Vector2i = _marked[i]
			r.position = View3D.to3(hex_center(hex), RING_HEIGHT * 4.0)
			r.scale = Vector3(pulse, 1.0, pulse)


func _build_view() -> void:
	_view = Node3D.new()
	_view.name = "View3D"
	add_child(_view)
	# Dark ground under the board, seen through the gaps between tiles.
	var ground := View3D.part(_view, View3D.cylinder(1.0, 1.0, 0.1, 6), View3D.mat(Color("0e1014")), Vector3(0, -TILE_DEPTH, 0))
	ground.scale = Vector3(map_radius * 2.2, 1, map_radius * 2.2)
	ground.rotation.y = PI / 6.0
	_hover_ring = View3D.part(_view, View3D.hex_ring(0.98, 0.86), View3D.mat(Color.WHITE, true))
	_hover_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_select_ring = View3D.part(_view, View3D.hex_ring(1.06, 0.9), View3D.mat(Color.WHITE, true))
	_select_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## Everything that changes how a hex looks.
func _hex_key(hex: Vector2i) -> Array:
	if is_placed(hex):
		var tile_owner := owner_of(hex)
		var col: Color = owner_colors.get(tile_owner, Color.TRANSPARENT) if tile_owner != NO_OWNER else Color.TRANSPARENT
		return [tiles[hex], col, level_of(hex), castle_hexes.get(hex, 0), improved.has(hex)]
	if can_place(hex):
		return ["playable"]
	return ["edge" if HexCoord.distance(HOME, hex) == map_radius else "fog"]


func _rebuild_hex(hex: Vector2i) -> void:
	if _hex_nodes.has(hex):
		(_hex_nodes[hex] as Node3D).queue_free()
	var root := Node3D.new()
	root.position = View3D.to3(hex_center(hex))
	_view.add_child(root)
	_hex_nodes[hex] = root
	var tile_r := (hex_size - 1.5) * View3D.SCALE
	if not is_placed(hex):
		var color := PLAYABLE_COLOR if can_place(hex) else (EDGE_FOG_COLOR if HexCoord.distance(HOME, hex) == map_radius else FOG_COLOR)
		# Fog sits a little lower than explored land.
		View3D.part(root, View3D.hex_prism(tile_r, TILE_DEPTH), View3D.mat(color), Vector3(0, -FOG_DROP, 0))
		return
	var terrain: int = tiles[hex]
	var has_castle := castle_hexes.has(hex)
	var castle_tile := castle_tile_path(hex)
	var model: Node3D = Terrain3D.castle_tile_model(castle_tile) if castle_tile != "" \
		else Terrain3D.tile_model(_model_terrain(hex), hash(hex), level_of(hex))
	if model != null and castle_tile != "":
		# A tile with the castle built into its own ground (the Castle node draws the
		# castle itself); its props were already cleared where the castle stands.
		model.rotation.y = _model_rot(hex)
		root.add_child(model)
	elif model != null:
		# A hand-made tile from art/, picked and turned per hex so repeats look different.
		model.rotation.y = _model_rot(hex)
		root.add_child(model)
		# A castle brings its own ground: its tile loses its props. Elsewhere props only
		# make way for buildings.
		var clear: Array = []
		if not has_castle:
			var spots := building_spots(hex)
			var used: Array = []
			if improved.has(hex):
				used.append(0)
			if not Terrain3D.has_level_tiles(terrain, hash(hex)):
				for i in mini(level_of(hex), spots.size()) - 1:
					used.append(i + 1)
			for i in used:
				var p: Vector3 = spots[i]
				var local := Vector3(p.x, 0, p.y).rotated(Vector3.UP, -model.rotation.y)
				clear.append(Vector3(local.x, local.z, p.z + 0.1))
		for props in model.find_children("*_Props", "", true, false):
			if has_castle:
				props.queue_free()
			elif not clear.is_empty():
				var mi := props as MeshInstance3D
				mi.mesh = Ground.cleared_props(_model_path(hex) + mi.name, mi.mesh, clear)
	else:
		View3D.part(root, View3D.hex_prism(tile_r, TILE_DEPTH), View3D.mat(Terrain.COLORS[terrain]))
		var art := Node3D.new()
		art.rotation.y = float(absi(hash(hex)) % 6) * PI / 3.0
		root.add_child(art)
		Terrain3D.decorate(art, terrain, hash(hex))
	var tile_owner := owner_of(hex)
	if tile_owner != NO_OWNER and owner_colors.has(tile_owner):
		var ring := View3D.part(root, View3D.hex_ring(tile_r - 0.02, tile_r - 0.12), View3D.mat(owner_colors[tile_owner], true), Vector3(0, RING_HEIGHT, 0))
		ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if has_castle or Terrain3D.has_level_tiles(_model_terrain(hex), hash(hex)):
		return
	# A building per level above 1, on the flattest spots after the improvement's.
	var turn := float(absi(hash(hex)) % 360) * PI / 180.0
	var spots := building_spots(hex)
	for i in mini(level_of(hex), spots.size()) - 1:
		var p: Vector3 = spots[i + 1]
		var at := Vector3(p.x, spot_height(hex, Vector2(p.x, p.y), p.z), p.y)
		var building := Terrain3D.level_model(terrain, i + 2)
		if building == null:
			Terrain3D.house(root, at, turn + i * PI * 0.5)
			continue
		building.position = at
		building.rotation.y = turn + i * PI * 0.5
		root.add_child(building)


# --- Ground ------------------------------------------------------------------

## What the tile model shows: under a castle without its own castle tile, hills flatten
## to plains.
func _model_terrain(hex: Vector2i) -> int:
	var t: int = tiles[hex]
	if castle_hexes.has(hex) and t == Terrain.Type.HILLS and castle_tile_path(hex) == "":
		return Terrain.Type.PLAINS
	return t


## The castle tile for a castle hex (the tile with that castle level built in), or "".
func castle_tile_path(hex: Vector2i) -> String:
	if not castle_hexes.has(hex):
		return ""
	return Terrain3D.castle_tile_path(tiles[hex], hash(hex), int(castle_hexes[hex]))


func _model_path(hex: Vector2i) -> String:
	var castle_tile := castle_tile_path(hex)
	return castle_tile if castle_tile != "" else Terrain3D.tile_path(_model_terrain(hex), hash(hex), level_of(hex))


## Where a castle on this hex stands, in map pixels: the keep's spot on a castle tile
## (a hilltop), or the middle of the hex. The same for every castle level.
func castle_site(hex: Vector2i) -> Vector2:
	var path := Terrain3D.castle_tile_path(tiles.get(hex, -1), hash(hex), 1)
	var info := Terrain3D.castle_tile_info(path)
	if not info.has("site"):
		return hex_center(hex)
	var p: Vector3 = (info["site"] as Vector3).rotated(Vector3.UP, _model_rot(hex))
	return hex_center(hex) + Vector2(p.x, p.z) / View3D.SCALE


func _model_rot(hex: Vector2i) -> float:
	return float(absi(hash(hex) >> 4) % 6) * PI / 3.0


## Height of the ground (world units) under a map position: the tile model's surface,
## or a castle's mound; fog sits a little lower.
func ground_height(pos: Vector2) -> float:
	var hex := hex_at(pos)
	if not is_placed(hex):
		return -FOG_DROP
	return _local_height(hex, (pos - hex_center(hex)) * View3D.SCALE)


## Ground height at an offset (world units) from the hex's middle.
func _local_height(hex: Vector2i, offset: Vector2) -> float:
	var g := Ground.grid(_model_path(hex), ["_Props", "_Soil", "_Castle"])
	var local := Vector3(offset.x, 0, offset.y).rotated(Vector3.UP, -_model_rot(hex))
	var h := Ground.sample(g, Vector2(local.x, local.z))
	if castle_hexes.has(hex) and castle_tile_path(hex) == "":
		var level := clampi(int(castle_hexes[hex]), 1, Castle.MAX_MODEL_LEVEL)
		h = maxf(h, Ground.sample(Ground.grid(Castle.MODEL_PATH % level, ["_Build"]), offset))
	return h


## Where a building of footprint `radius` at `offset` stands: the average ground under
## it (its plinth reaches down to the lowest point).
func spot_height(hex: Vector2i, offset: Vector2, radius: float) -> float:
	var total := _local_height(hex, offset)
	for i in 6:
		total += _local_height(hex, offset + Vector2.RIGHT.rotated(i * PI / 3.0) * radius)
	return total / 7.0


## How uneven the ground is under a footprint (highest minus lowest point).
func _roughness(hex: Vector2i, offset: Vector2, radius: float) -> float:
	var lo := INF
	var hi := -INF
	for r in [0.0, radius * 0.5, radius]:
		for i in (1 if r == 0.0 else 6):
			var h := _local_height(hex, offset + Vector2.RIGHT.rotated(i * PI / 3.0) * r)
			lo = minf(lo, h)
			hi = maxf(hi, h)
	return hi - lo


## Footprint radius (world units) of an improvement and of a level building.
const IMPROVEMENT_RADIUS := 0.26
const LEVEL_BUILDING_RADIUS := 0.17

## Where buildings go on a tile, as Vector3(x, z, radius) offsets in world units from its
## middle: [0] the improvement, then one per tile level above 1. Picked from fixed
## candidates, flattest and lowest first, so nothing perches on a peak.
func building_spots(hex: Vector2i) -> Array:
	var key := [hex, _model_path(hex), castle_hexes.get(hex, 0)]
	if _spots.has(key):
		return _spots[key]
	var candidates: Array[Vector2] = [Vector2.ZERO]
	for i in 6:
		candidates.append(Vector2.RIGHT.rotated(PI / 6.0 + i * PI / 3.0) * 0.45)
		candidates.append(Vector2.RIGHT.rotated(i * PI / 3.0) * 0.5)
	var scored: Array = []
	for c in candidates:
		var score := _roughness(hex, c, IMPROVEMENT_RADIUS) + _local_height(hex, c) * 0.3 + c.length() * 0.08
		scored.append([score, c])
	scored.sort_custom(func(a, b): return a[0] < b[0])
	var out: Array = []
	for entry in scored:
		var c: Vector2 = entry[1]
		var r := IMPROVEMENT_RADIUS if out.is_empty() else LEVEL_BUILDING_RADIUS
		var clear := true
		for o in out:
			if c.distance_to(Vector2(o.x, o.y)) < r + o.z + 0.06:
				clear = false
		if clear:
			out.append(Vector3(c.x, c.y, r))
		if out.size() == Balance.TILE_MAX_LEVEL:
			break
	_spots[key] = out
	return out


## Where a tile's improvement stands, in map pixels.
func improvement_spot(hex: Vector2i) -> Vector2:
	var p: Vector3 = building_spots(hex)[0]
	return hex_center(hex) + Vector2(p.x, p.y) / View3D.SCALE
