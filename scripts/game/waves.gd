class_name Waves
extends RefCounted
## Wave generation. Waves are not telegraphed: composition and directions are rolled when the wave starts.

const DIRECTIONS := {"N": -90.0, "E": 0.0, "S": 90.0, "W": 180.0}
const SECTOR_HALF_ANGLE := 35.0


## Enemies in wave w: 2 + 2w + WAVE_GROWTH × w², rounded down, up to LATE_WAVE_START
## (small early waves while land is still raising an army, then steep growth); after
## that, LATE_WAVE_EXTRA more per wave.
static func size(wave: int) -> int:
	var w := mini(wave, Balance.LATE_WAVE_START)
	var n := 2 + 2 * w + int(Balance.WAVE_GROWTH * w * w)
	return n + Balance.LATE_WAVE_EXTRA * maxi(0, wave - Balance.LATE_WAVE_START)


## Enemy HP and damage multiplier in wave w: 1 up to LATE_WAVE_START, then
## LATE_WAVE_TOUGHNESS more per wave (×1.76 at wave 50).
static func toughness(wave: int) -> float:
	return 1.0 + Balance.LATE_WAVE_TOUGHNESS * maxi(0, wave - Balance.LATE_WAVE_START)


## direction name -> Array of unit types.
static func composition(wave: int) -> Dictionary:
	var total := Waves.size(wave)
	var dir_count := clampi(1 + int(wave / 4.0), 1, 4)
	var dirs: Array = DIRECTIONS.keys()
	dirs.shuffle()
	dirs = dirs.slice(0, dir_count)
	var knight_share := 0.0 if wave < 3 else minf(0.05 * (wave - 2), 0.3)
	var heavy_share := minf(0.25 + 0.02 * wave, 0.4)
	var result := {}
	for d in dirs:
		result[d] = []
	for i in total:
		var roll := randf()
		var t: int = Balance.UnitType.LIGHT
		if roll < knight_share:
			t = Balance.UnitType.KNIGHT
		elif roll < knight_share + heavy_share:
			t = Balance.UnitType.HEAVY
		var d = dirs[i] if i < dirs.size() else dirs[randi() % dirs.size()]
		result[d].append(t)
	return result


## Passable hexes on the map edge facing a direction.
static func edge_hexes(dir_name: String, map: HexMap) -> Array:
	var center_angle := deg_to_rad(DIRECTIONS[dir_name])
	var out: Array = []
	for h in HexCoord.in_radius(HexMap.HOME, map.map_radius):
		if HexCoord.distance(HexMap.HOME, h) != map.map_radius or not map.is_passable_hex(h):
			continue
		if absf(angle_difference(center_angle, map.hex_center(h).angle())) <= deg_to_rad(SECTOR_HALF_ANGLE):
			out.append(h)
	return out


## Spawn entries {"type", "pos", "at"} sorted by "at" (seconds into the wave). Each
## direction trickles its enemies in at SPAWN_INTERVAL, all directions at once.
## `scripted`: a fixed composition (the tutorial's) instead of a rolled one.
static func build_spawn_queue(wave: int, map: HexMap, scripted: Dictionary = {}) -> Array:
	var comp := scripted if not scripted.is_empty() else composition(wave)
	var queue: Array = []
	for d in comp:
		var edges := edge_hexes(d, map)
		if edges.is_empty():
			continue
		var i := 0
		for t in comp[d]:
			var at := maxf(0.0, i * Balance.SPAWN_INTERVAL + randf_range(-Balance.SPAWN_JITTER, Balance.SPAWN_JITTER))
			queue.append({"type": t, "pos": spawn_point(edges, map), "at": at})
			i += 1
	queue.sort_custom(func(a, b): return a["at"] < b["at"])
	return queue


static func spawn_point(edges: Array, map: HexMap) -> Vector2:
	var h: Vector2i = edges[randi() % edges.size()]
	var s := Balance.SPAWN_SCATTER
	return map.hex_center(h) + Vector2(randf_range(-s, s), randf_range(-s, s))
