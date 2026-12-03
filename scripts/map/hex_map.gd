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
## Vector2i -> true for hexes with a castle on them; their tile is drawn as bare ground.
var castle_hexes: Dictionary = {}

var hover_hex := Vector2i.ZERO
var hover_state: int = Hover.NONE
var selected_hex := Vector2i.ZERO
var has_selection := false

var _astar := AStar2D.new()
var _ids: Dictionary = {}

var _view: Node3D
var _view_sig := 0
## Vector2i -> Node3D for that hex, and the state it was last built from.
var _hex_nodes: Dictionary = {}
var _hex_keys: Dictionary = {}
var _hover_ring: MeshInstance3D
var _select_ring: MeshInstance3D


func _init() -> void:
	var hexes := HexCoord.in_radius(HOME, map_radius)
	for i in hexes.size():
		_ids[hexes[i]] = i
		_astar.add_point(i, HexCoord.to_pixel(hexes[i], hex_size))
	for h in hexes:
		for n in HexCoord.neighbors(h):
			if _ids.has(n):
				_astar.connect_points(_ids[h], _ids[n])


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


## Unexplored fog counts as open ground (OPEN design question — placeholder).
func is_passable_hex(hex: Vector2i) -> bool:
	if not is_in_bounds(hex):
		return false
	return not tiles.has(hex) or Terrain.is_passable(tiles[hex])


func is_passable_at(pos: Vector2) -> bool:
	return is_passable_hex(hex_at(pos))


func segment_passable(a: Vector2, b: Vector2) -> bool:
	var steps := maxi(1, ceili(a.distance_to(b) / (hex_size * 0.25)))
	for i in steps + 1:
		if not is_passable_at(a.lerp(b, float(i) / steps)):
			return false
	return true


## Waypoints from `from` to `to` through passable hexes; empty if unreachable.
func find_path(from: Vector2, to: Vector2) -> PackedVector2Array:
	var a := hex_at(from)
	var b := hex_at(to)
	if not _ids.has(a) or not _ids.has(b):
		return PackedVector2Array()
	var ia: int = _ids[a]
	var ib: int = _ids[b]
	if _astar.is_point_disabled(ia) or _astar.is_point_disabled(ib):
		return PackedVector2Array()
	var path := _astar.get_point_path(ia, ib)
	if not path.is_empty():
		path.append(to)
	return path


# --- Mutation ----------------------------------------------------------------

func place_tile(hex: Vector2i, terrain: int, tile_owner: int = NO_OWNER) -> void:
	tiles[hex] = terrain
	owners[hex] = tile_owner
	if _ids.has(hex):
		_astar.set_point_disabled(_ids[hex], not Terrain.is_passable(terrain))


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


# --- Rendering (3D) ----------------------------------------------------------

func level_of(hex: Vector2i) -> int:
	return levels.get(hex, 1)


## Rebuilds the 3D look of any hex whose state changed since the last frame.
func _process(_delta: float) -> void:
	if _view == null:
		_build_view()
	var sig := [tiles, owners, levels, owner_colors, castle_hexes].hash()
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
		return [tiles[hex], col, level_of(hex), castle_hexes.has(hex)]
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
	# A castle brings its own ground: under it, hills flatten to plains and trees and
	# other props are cleared.
	var model_terrain := Terrain.Type.PLAINS if has_castle and terrain == Terrain.Type.HILLS else terrain
	var model := Terrain3D.tile_model(model_terrain, hash(hex))
	if model != null:
		# A hand-made tile from art/, picked and turned per hex so repeats look different.
		model.rotation.y = float(absi(hash(hex) >> 4) % 6) * PI / 3.0
		root.add_child(model)
		if has_castle:
			for props in model.find_children("*_Props", "", true, false):
				props.queue_free()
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
	if has_castle:
		return
	# A cottage per level above 1, on opposite sides of the middle (where an improvement sits).
	var turn := float(absi(hash(hex)) % 360) * PI / 180.0
	for i in level_of(hex) - 1:
		var dir := Vector2.RIGHT.rotated(turn + i * PI)
		Terrain3D.house(root, Vector3(dir.x * 0.58, 0, dir.y * 0.5), -turn)
