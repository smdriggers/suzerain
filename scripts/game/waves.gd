class_name Waves
extends RefCounted
## Wave generation. Waves are not telegraphed: composition and directions are rolled when the wave starts.

const DIRECTIONS := {"N": -90.0, "E": 0.0, "S": 90.0, "W": 180.0}
const SECTOR_HALF_ANGLE := 35.0


## Enemies in wave w: 2 + 2w + WAVE_GROWTH × w², rounded down. Small early waves while
## land is still raising an army, then steep growth.
static func size(wave: int) -> int:
	return 2 + 2 * wave + int(Balance.WAVE_GROWTH * wave * wave)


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


## Spawn entries {"type", "pos"}, interleaved across directions so they arrive together.
static func build_spawn_queue(wave: int, map: HexMap) -> Array:
	var comp := composition(wave)
	var lanes: Array = []
	for d in comp:
		var edges := edge_hexes(d, map)
		if edges.is_empty():
			continue
		var lane: Array = []
		for t in comp[d]:
			lane.append({"type": t, "pos": spawn_point(edges, map)})
		lanes.append(lane)
	var queue: Array = []
	var i := 0
	var more := true
	while more:
		more = false
		for lane in lanes:
			if i < lane.size():
				queue.append(lane[i])
				more = true
		i += 1
	return queue


static func spawn_point(edges: Array, map: HexMap) -> Vector2:
	var h: Vector2i = edges[randi() % edges.size()]
	return map.hex_center(h) + Vector2(randf_range(-10.0, 10.0), randf_range(-10.0, 10.0))
