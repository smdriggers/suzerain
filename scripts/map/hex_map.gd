class_name HexMap
extends Node2D
## Holds placed tiles and draws the map: placed tiles, fog, and playable hexes.
## Placeholder rendering via _draw() until there's art.

signal tile_placed(hex: Vector2i, terrain: Terrain.Type)

@export var hex_size := 40.0
## Hexes this many steps from the center form the playable area's edge.
@export var map_radius := 8

const HOME := Vector2i.ZERO
const FOG_COLOR := Color("1c1f26")
const PLAYABLE_COLOR := Color("3a4152")

## Placed tiles: Vector2i -> Terrain.Type
var tiles: Dictionary = {}


func _ready() -> void:
	place_tile(HOME, Terrain.Type.PLAINS)


func is_in_bounds(hex: Vector2i) -> bool:
	return HexCoord.distance(HOME, hex) <= map_radius


func is_placed(hex: Vector2i) -> bool:
	return tiles.has(hex)


## A land tile can go on any open, in-bounds hex touching at least one placed tile.
func can_place(hex: Vector2i) -> bool:
	if is_placed(hex) or not is_in_bounds(hex):
		return false
	for n in HexCoord.neighbors(hex):
		if is_placed(n):
			return true
	return false


func place_tile(hex: Vector2i, terrain: Terrain.Type) -> void:
	tiles[hex] = terrain
	tile_placed.emit(hex, terrain)
	queue_redraw()


func _draw() -> void:
	var outline := HexCoord.corners(hex_size)
	for hex in HexCoord.in_radius(HOME, map_radius):
		var center := HexCoord.to_pixel(hex, hex_size)
		var pts := PackedVector2Array()
		for p in outline:
			pts.append(center + p)
		var color := FOG_COLOR
		if is_placed(hex):
			color = Terrain.COLORS[tiles[hex]]
		elif can_place(hex):
			color = PLAYABLE_COLOR
		draw_colored_polygon(pts, color)
		pts.append(pts[0])
		draw_polyline(pts, Color(0, 0, 0, 0.4), 1.0)
	# Home castle marker.
	draw_circle(HexCoord.to_pixel(HOME, hex_size), hex_size * 0.35, Color("d9c27a"))
