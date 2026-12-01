class_name Terrain
extends RefCounted
## Terrain types and their placeholder art. Yields live in Balance.

enum Type { PLAINS, HILLS, WOODS, MOUNTAINS }

const NAMES := {
	Type.PLAINS: "Plains",
	Type.HILLS: "Hills",
	Type.WOODS: "Woods",
	Type.MOUNTAINS: "Mountains",
}

const COLORS := {
	Type.PLAINS: Color("9bb85a"),
	Type.HILLS: Color("b59a5c"),
	Type.WOODS: Color("4f7a3a"),
	Type.MOUNTAINS: Color("8a8a8a"),
}


static func is_passable(type: int) -> bool:
	return type != Type.MOUNTAINS


## Draws a terrain's decoration centered at `c`. `s` scales it (1.0 = a 40px hex).
## `seed_value` varies the layout so neighbouring tiles don't look identical.
static func draw_art(canvas: CanvasItem, type: int, c: Vector2, s: float, seed_value: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var base: Color = COLORS[type]
	match type:
		Type.PLAINS:
			var tuft := base.darkened(0.3)
			for i in 6:
				var p := c + Vector2(rng.randf_range(-22, 22), rng.randf_range(-18, 18)) * s
				canvas.draw_line(p, p + Vector2(-2, -4) * s, tuft, 1.2 * s)
				canvas.draw_line(p, p + Vector2(2, -4) * s, tuft, 1.2 * s)
			if rng.randf() < 0.6:
				canvas.draw_circle(c + Vector2(rng.randf_range(-15, 15), rng.randf_range(-12, 12)) * s, 1.8 * s, Color("f4e9a8"))
		Type.HILLS:
			var offsets := [Vector2(-10, 8), Vector2(10, -4), Vector2(rng.randf_range(-6, 6), rng.randf_range(10, 16))]
			for i in 2 + rng.randi() % 2:
				var p: Vector2 = c + offsets[i] * s
				var r := rng.randf_range(9, 12) * s
				canvas.draw_colored_polygon(_dome(p, r), base.darkened(0.18))
				canvas.draw_arc(p, r, PI * 1.15, PI * 1.6, 8, base.lightened(0.3), 1.5 * s)
		Type.WOODS:
			var spots := [Vector2(-12, 8), Vector2(11, 10), Vector2(-2, -10), Vector2(14, -8), Vector2(-16, -6)]
			for i in 4 + rng.randi() % 2:
				var p: Vector2 = c + (spots[i] + Vector2(rng.randf_range(-3, 3), rng.randf_range(-3, 3))) * s
				canvas.draw_rect(Rect2(p + Vector2(-1.2, 2) * s, Vector2(2.4, 5) * s), Color("5b3a22"))
				canvas.draw_circle(p, 6.5 * s, base.darkened(0.25))
				canvas.draw_circle(p + Vector2(-1.5, -1.5) * s, 3.5 * s, base.lightened(0.15))
		Type.MOUNTAINS:
			_peak(canvas, c + Vector2(-5, 10) * s, 16 * s, 26 * s, base.darkened(0.25))
			_peak(canvas, c + Vector2(11, 12) * s, 11 * s, 18 * s, base.darkened(0.12))


static func _dome(p: Vector2, r: float) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in 9:
		pts.append(p + Vector2.from_angle(PI + PI * i / 8.0) * Vector2(r, r * 0.7))
	return pts


static func _peak(canvas: CanvasItem, foot: Vector2, half_w: float, h: float, col: Color) -> void:
	var top := foot + Vector2(0, -h)
	canvas.draw_colored_polygon(PackedVector2Array([foot + Vector2(-half_w, 0), top, foot + Vector2(half_w, 0)]), col)
	var snow := 0.3
	canvas.draw_colored_polygon(PackedVector2Array([
		top, top.lerp(foot + Vector2(half_w, 0), snow), top + Vector2(0, h * snow * 0.8),
		top.lerp(foot + Vector2(-half_w, 0), snow)]), Color("eef2f5"))
