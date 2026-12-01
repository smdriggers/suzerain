class_name HexMap
extends Node2D
## Placed tiles, ownership, pathfinding, and placeholder map rendering.
## Terrain is tracked per hex; units move fluidly, using the hex graph only to route around mountains.

enum Hover { NONE, NEUTRAL, VALID, INVALID }

const NO_OWNER := -1
const PLAYER := 0
const HOME := Vector2i.ZERO

const FOG_COLOR := Color("1c1f26")
const EDGE_FOG_COLOR := Color("2c2026")
const PLAYABLE_COLOR := Color("3a4152")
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

var hover_hex := Vector2i.ZERO
var hover_state: int = Hover.NONE
var selected_hex := Vector2i.ZERO
var has_selection := false

var _astar := AStar2D.new()
var _ids: Dictionary = {}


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


## Unexplored fog counts as open ground (OPEN design question â€” placeholder).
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
	queue_redraw()


func set_tile_owner(hex: Vector2i, id: int) -> void:
	owners[hex] = id
	queue_redraw()


func set_hover(hex: Vector2i, state: int) -> void:
	if hex == hover_hex and state == hover_state:
		return
	hover_hex = hex
	hover_state = state
	queue_redraw()


func set_selected(hex: Vector2i, on: bool) -> void:
	selected_hex = hex
	has_selection = on
	queue_redraw()


# --- Rendering ---------------------------------------------------------------

func _draw() -> void:
	var outline := HexCoord.corners(hex_size)
	var inner := HexCoord.corners(hex_size - 4.0)
	for hex in HexCoord.in_radius(HOME, map_radius):
		var center := hex_center(hex)
		var color := FOG_COLOR
		if is_placed(hex):
			color = Terrain.COLORS[tiles[hex]]
		elif can_place(hex):
			color = PLAYABLE_COLOR
		elif HexCoord.distance(HOME, hex) == map_radius:
			color = EDGE_FOG_COLOR
		draw_colored_polygon(_shifted(outline, center), color)
		draw_polyline(_closed(outline, center), Color(0, 0, 0, 0.35), 1.0)
		if is_placed(hex):
			_draw_glyph(tiles[hex], center)
			var tile_owner := owner_of(hex)
			if tile_owner != NO_OWNER and owner_colors.has(tile_owner):
				draw_polyline(_closed(inner, center), owner_colors[tile_owner], 3.0)
	if hover_state != Hover.NONE and is_in_bounds(hover_hex):
		draw_polyline(_closed(outline, hex_center(hover_hex)), HOVER_COLORS[hover_state], 2.5)
	if has_selection:
		draw_polyline(_closed(HexCoord.corners(hex_size + 2.0), hex_center(selected_hex)), Color.WHITE, 3.0)


func _draw_glyph(terrain: int, c: Vector2) -> void:
	var ink := Color(0, 0, 0, 0.25)
	match terrain:
		Terrain.Type.MOUNTAINS:
			draw_colored_polygon(PackedVector2Array([c + Vector2(-16, 10), c + Vector2(-2, -14), c + Vector2(12, 10)]), Color(0, 0, 0, 0.2))
			draw_colored_polygon(PackedVector2Array([c + Vector2(2, 10), c + Vector2(12, -6), c + Vector2(22, 10)]), Color(0, 0, 0, 0.15))
		Terrain.Type.WOODS:
			for p in [Vector2(-12, 6), Vector2(10, 8), Vector2(-2, -12), Vector2(14, -8)]:
				draw_circle(c + p, 6.0, ink)
		Terrain.Type.HILLS:
			draw_arc(c + Vector2(-8, 8), 10.0, PI, TAU, 10, ink, 2.0)
			draw_arc(c + Vector2(10, -4), 9.0, PI, TAU, 10, ink, 2.0)


func _shifted(points: PackedVector2Array, offset: Vector2) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p in points:
		out.append(p + offset)
	return out


func _closed(points: PackedVector2Array, offset: Vector2) -> PackedVector2Array:
	var out := _shifted(points, offset)
	out.append(out[0])
	return out
