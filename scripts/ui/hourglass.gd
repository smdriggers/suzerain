class_name Hourglass
extends Control
## An hourglass whose sand drains from top to bottom as the build phase runs out.

const FRAME := Color("5a3d22")
const GLASS := Color(0.85, 0.92, 1.0, 0.35)
const SAND := Color("e8c170")

## 1 = a full top bulb (the phase just began), 0 = all the sand has run through.
var fraction := 1.0
## The sand's colour, warmed by the HUD as the wave nears.
var sand_color := SAND
var _t := 0.0


func _process(delta: float) -> void:
	if not visible:
		return
	_t += delta
	queue_redraw()


func _draw() -> void:
	var w := size.x
	var h := size.y
	var cx := w * 0.5
	var cap := 5.0
	var top := cap
	var bottom := h - cap
	var mid := h * 0.5
	var half := w * 0.5 - 4.0
	var neck := 2.0
	# Glass bulbs.
	var upper := PackedVector2Array([Vector2(cx - half, top), Vector2(cx + half, top), Vector2(cx + neck, mid), Vector2(cx - neck, mid)])
	var lower := PackedVector2Array([Vector2(cx - neck, mid), Vector2(cx + neck, mid), Vector2(cx + half, bottom), Vector2(cx - half, bottom)])
	draw_colored_polygon(upper, GLASS)
	draw_colored_polygon(lower, GLASS)
	var f := clampf(fraction, 0.0, 1.0)
	# Sand left in the top bulb: a triangle-ish wedge sitting down in the neck.
	if f > 0.0:
		var depth := (mid - top) * sqrt(f)
		var y := mid - depth
		var half_at := neck + (half - neck) * (depth / (mid - top))
		draw_colored_polygon(PackedVector2Array([Vector2(cx - half_at, y), Vector2(cx + half_at, y), Vector2(cx + neck, mid), Vector2(cx - neck, mid)]), sand_color)
	# Sand piled in the bottom bulb.
	var fallen := 1.0 - f
	if fallen > 0.0:
		var pile := (bottom - mid) * sqrt(fallen) * 0.9
		var y2 := bottom - pile
		var half_at2 := half - (half - neck) * (pile / (bottom - mid))
		draw_colored_polygon(PackedVector2Array([Vector2(cx - half_at2 * 0.4, y2), Vector2(cx + half_at2 * 0.4, y2), Vector2(cx + half, bottom), Vector2(cx - half, bottom)]), sand_color)
	# The falling stream, with grains flickering down it.
	if f > 0.0:
		draw_line(Vector2(cx, mid), Vector2(cx, bottom - 2.0), sand_color.darkened(0.1), 1.5)
		for i in 3:
			var gy := mid + fposmod(_t * 60.0 + i * 9.0, bottom - mid)
			draw_circle(Vector2(cx + sin(_t * 20.0 + i) * 0.6, gy), 1.2, sand_color.lightened(0.3))
	# Glass outline and the wooden caps and posts.
	draw_polyline(PackedVector2Array([Vector2(cx - half, top), Vector2(cx - neck, mid), Vector2(cx - half, bottom)]), Color(1, 1, 1, 0.5), 1.5)
	draw_polyline(PackedVector2Array([Vector2(cx + half, top), Vector2(cx + neck, mid), Vector2(cx + half, bottom)]), Color(1, 1, 1, 0.5), 1.5)
	draw_rect(Rect2(0, 0, w, cap), FRAME)
	draw_rect(Rect2(0, h - cap, w, cap), FRAME)
	draw_line(Vector2(2, cap), Vector2(2, h - cap), FRAME, 2.0)
	draw_line(Vector2(w - 2, cap), Vector2(w - 2, h - cap), FRAME, 2.0)
