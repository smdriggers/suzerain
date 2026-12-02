class_name HexCoord
extends RefCounted
## Axial hex coordinate math, pointy-top orientation.
## Coordinates are stored as Vector2i(q, r); the implied cube s = -q - r.

## Neighbor offsets, starting east and going counter-clockwise.
const DIRECTIONS: Array[Vector2i] = [
	Vector2i(1, 0), Vector2i(1, -1), Vector2i(0, -1),
	Vector2i(-1, 0), Vector2i(-1, 1), Vector2i(0, 1),
]


static func neighbors(hex: Vector2i) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	for d in DIRECTIONS:
		result.append(hex + d)
	return result


static func distance(a: Vector2i, b: Vector2i) -> int:
	var d := a - b
	@warning_ignore("integer_division")
	return (absi(d.x) + absi(d.x + d.y) + absi(d.y)) / 2


## All hexes within `radius` steps of `center` (inclusive).
static func in_radius(center: Vector2i, radius: int) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	for q in range(-radius, radius + 1):
		for r in range(maxi(-radius, -q - radius), mini(radius, -q + radius) + 1):
			result.append(center + Vector2i(q, r))
	return result


## Center of a hex in pixels, for hexes of the given outer radius.
static func to_pixel(hex: Vector2i, size: float) -> Vector2:
	var x := size * (sqrt(3.0) * hex.x + sqrt(3.0) / 2.0 * hex.y)
	var y := size * (1.5 * hex.y)
	return Vector2(x, y)


## The hex containing a pixel position.
static func from_pixel(pos: Vector2, size: float) -> Vector2i:
	var q := (sqrt(3.0) / 3.0 * pos.x - 1.0 / 3.0 * pos.y) / size
	var r := (2.0 / 3.0 * pos.y) / size
	return round_axial(q, r)


static func round_axial(q: float, r: float) -> Vector2i:
	var s := -q - r
	var rq := roundf(q)
	var rr := roundf(r)
	var rs := roundf(s)
	var dq := absf(rq - q)
	var dr := absf(rr - r)
	var ds := absf(rs - s)
	if dq > dr and dq > ds:
		rq = -rr - rs
	elif dr > ds:
		rr = -rq - rs
	return Vector2i(int(rq), int(rr))


## The six corner points of a hex, relative to its center.
static func corners(size: float) -> PackedVector2Array:
	var points := PackedVector2Array()
	for i in 6:
		var angle := deg_to_rad(60.0 * i - 30.0)
		points.append(Vector2(cos(angle), sin(angle)) * size)
	return points
