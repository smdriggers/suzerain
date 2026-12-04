class_name WoodBox
extends StyleBox
## A wooden panel: planks of generated grain inside a dark frame with brass nails.

const FRAME := Color("2a1a0e")
const BEVEL := Color(1.0, 0.85, 0.6, 0.18)
const NAIL := Color("c9a24a")
const TEX_SIZE := Vector2i(512, 256)

static var _grain: ImageTexture

## How dark the wood is (1 = as generated).
var shade := 1.0
var frame_width := 3.0
var nails := true


func _init(margin := 10.0) -> void:
	set_content_margin_all(margin)


func _draw(to_canvas_item: RID, rect: Rect2) -> void:
	var tex := grain()
	var rs := RenderingServer
	var tint := Color(shade, shade, shade)
	# Tile the grain by hand (tiling needs repeat on the node, which we don't own).
	var y := 0.0
	while y < rect.size.y:
		var x := 0.0
		var h := minf(TEX_SIZE.y, rect.size.y - y)
		while x < rect.size.x:
			var w := minf(TEX_SIZE.x, rect.size.x - x)
			rs.canvas_item_add_texture_rect_region(to_canvas_item, Rect2(rect.position + Vector2(x, y), Vector2(w, h)),
				tex.get_rid(), Rect2(0, 0, w, h), tint)
			x += TEX_SIZE.x
		y += TEX_SIZE.y
	# Frame, with a light bevel just inside it.
	var f := frame_width
	var r := rect
	rs.canvas_item_add_rect(to_canvas_item, Rect2(r.position, Vector2(r.size.x, f)), FRAME)
	rs.canvas_item_add_rect(to_canvas_item, Rect2(r.position + Vector2(0, r.size.y - f), Vector2(r.size.x, f)), FRAME)
	rs.canvas_item_add_rect(to_canvas_item, Rect2(r.position, Vector2(f, r.size.y)), FRAME)
	rs.canvas_item_add_rect(to_canvas_item, Rect2(r.position + Vector2(r.size.x - f, 0), Vector2(f, r.size.y)), FRAME)
	rs.canvas_item_add_rect(to_canvas_item, Rect2(r.position + Vector2(f, f), Vector2(r.size.x - 2 * f, 1)), BEVEL)
	rs.canvas_item_add_rect(to_canvas_item, Rect2(r.position + Vector2(f, f), Vector2(1, r.size.y - 2 * f)), BEVEL)
	if nails and r.size.x > 40 and r.size.y > 30:
		for c in [Vector2(f + 5, f + 5), Vector2(r.size.x - f - 5, f + 5), Vector2(f + 5, r.size.y - f - 5), Vector2(r.size.x - f - 5, r.size.y - f - 5)]:
			rs.canvas_item_add_circle(to_canvas_item, r.position + c, 2.6, FRAME)
			rs.canvas_item_add_circle(to_canvas_item, r.position + c - Vector2(0.5, 0.5), 1.8, NAIL)


## The shared plank texture: horizontal grain, knots, and seams between planks.
static func grain() -> ImageTexture:
	if _grain != null:
		return _grain
	var img := Image.create(TEX_SIZE.x, TEX_SIZE.y, false, Image.FORMAT_RGB8)
	var noise := FastNoiseLite.new()
	noise.seed = 7
	noise.frequency = 0.02
	var fine := FastNoiseLite.new()
	fine.seed = 11
	fine.frequency = 0.3
	var light := Color("7a5232")
	var dark := Color("4a2f1a")
	const PLANK := 32
	for y in TEX_SIZE.y:
		var plank := y / PLANK
		var plank_tint := 0.92 + 0.08 * sin(plank * 2.7)
		for x in TEX_SIZE.x:
			# Grain lines run along x: stretch the noise and band it.
			var n := noise.get_noise_2d(x * 0.15 + plank * 97.0, y * 2.2)
			var band := 0.5 + 0.5 * sin((n * 9.0 + y * 0.35) * TAU * 0.5)
			var speck := fine.get_noise_2d(x * 0.4, y * 3.0) * 0.08
			var c := dark.lerp(light, clampf(band * 0.75 + 0.15 + speck, 0.0, 1.0)) * plank_tint
			if y % PLANK == 0:
				c = Color("24160b")
			elif y % PLANK == 1:
				c = c.lightened(0.12)
			img.set_pixel(x, y, Color(c.r, c.g, c.b))
	_grain = ImageTexture.create_from_image(img)
	return _grain


## The game's UI theme: wooden buttons and parchment-coloured text.
static func make_theme() -> Theme:
	var t := Theme.new()
	var ink := Color("f2e6c8")
	t.set_color("font_color", "Label", ink)
	t.set_color("font_color", "Button", ink)
	t.set_color("font_hover_color", "Button", Color("fff6dc"))
	t.set_color("font_pressed_color", "Button", Color("e8c170"))
	t.set_color("font_disabled_color", "Button", Color(0.95, 0.9, 0.78, 0.4))
	t.set_color("font_color", "CheckBox", ink)
	t.set_color("font_outline_color", "Label", Color(0, 0, 0, 0.6))
	t.set_constant("outline_size", "Label", 2)
	var states := {"normal": "5a3a22", "hover": "6e4a2c", "pressed": "3e2716", "disabled": "4a3424"}
	for s in states:
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(states[s])
		if s == "disabled":
			sb.bg_color.a = 0.6
		sb.border_color = Color("24160b")
		sb.set_border_width_all(2)
		sb.border_width_top = 1 if s != "pressed" else 3
		sb.set_corner_radius_all(3)
		sb.content_margin_left = 12
		sb.content_margin_right = 12
		sb.content_margin_top = 5
		sb.content_margin_bottom = 5
		if s == "normal" or s == "hover":
			sb.shadow_color = Color(0, 0, 0, 0.35)
			sb.shadow_size = 2
			sb.shadow_offset = Vector2(0, 2)
		t.set_stylebox(s, "Button", sb)
	t.set_stylebox("focus", "Button", StyleBoxEmpty.new())
	return t
