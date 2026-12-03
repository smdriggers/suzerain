class_name ActionButton
extends Button
## A square icon button for a tile action, with its cost underneath. The icon is drawn in
## code; what the action does is in the tooltip.

enum Icon { CLAIM, GRANT, LEVEL, CASTLE, RELEASE, UPGRADE_CASTLE }

const SIZE := Vector2(46, 56)
const FACE := Color("e8dcc0")
const INK := Color("2b2118")
const GOLD := Color("f2d36b")

var icon_id: int = Icon.CLAIM
var cost_text := ""
## The flag colour for claim and grant (yours or the lord's).
var tint := Color.WHITE
var _hovered := false


func setup(id: int, tip: String, cost: String, col: Color, enabled: bool) -> void:
	icon_id = id
	tooltip_text = tip
	cost_text = cost
	tint = col
	disabled = not enabled
	flat = true
	focus_mode = Control.FOCUS_NONE
	custom_minimum_size = SIZE
	mouse_entered.connect(_set_hover.bind(true))
	mouse_exited.connect(_set_hover.bind(false))


func _set_hover(on: bool) -> void:
	_hovered = on
	queue_redraw()


func _draw() -> void:
	var dim := 0.5 if disabled else 1.0
	var box := Rect2(Vector2(2, 2), Vector2(SIZE.x - 4, SIZE.x - 4))
	var sb := StyleBoxFlat.new()
	sb.bg_color = FACE.darkened(1.0 - dim) if not (_hovered and not disabled) else FACE.lightened(0.15)
	sb.border_color = GOLD if _hovered and not disabled else INK
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(6)
	draw_style_box(sb, box)
	var ink := INK.lerp(FACE, 0.45) if disabled else INK
	_draw_icon(box.get_center(), ink, tint.darkened(1.0 - dim))
	if cost_text != "":
		var font := get_theme_default_font()
		draw_string(font, Vector2(0, SIZE.y - 1), cost_text, HORIZONTAL_ALIGNMENT_CENTER, SIZE.x, 12,
			GOLD.darkened(1.0 - dim))


func _draw_icon(c: Vector2, ink: Color, flag: Color) -> void:
	match icon_id:
		Icon.CLAIM:
			_flag(c, ink, flag)
		Icon.GRANT:
			# A flag handed over: the lord's flag with an arrow toward it.
			_flag(c + Vector2(5, 0), ink, flag)
			draw_line(c + Vector2(-14, 6), c + Vector2(-4, 6), ink, 2.5)
			draw_colored_polygon(PackedVector2Array([c + Vector2(-3, 1), c + Vector2(3, 6), c + Vector2(-3, 11)]), ink)
		Icon.LEVEL:
			_house(c + Vector2(-3, 3), ink)
			_up_arrow(c + Vector2(10, -2), Color("4d7a3d") if ink == INK else ink)
		Icon.CASTLE:
			_tower(c, ink)
		Icon.UPGRADE_CASTLE:
			_tower(c + Vector2(-4, 0), ink)
			_up_arrow(c + Vector2(11, -2), Color("4d7a3d") if ink == INK else ink)
		Icon.RELEASE:
			_flag(c, ink, Color("f4f1ea") if ink == INK else ink)
			draw_line(c + Vector2(-12, -12), c + Vector2(12, 12), Color("a33a2a") if ink == INK else ink, 3.0)


func _flag(c: Vector2, ink: Color, cloth: Color) -> void:
	draw_line(c + Vector2(-7, -13), c + Vector2(-7, 14), ink, 2.5)
	var pts := PackedVector2Array([c + Vector2(-6, -13), c + Vector2(10, -9), c + Vector2(-6, -3)])
	draw_colored_polygon(pts, cloth)
	pts.append(pts[0])
	draw_polyline(pts, ink, 1.5)


func _house(c: Vector2, ink: Color) -> void:
	draw_rect(Rect2(c + Vector2(-9, -3), Vector2(18, 12)), ink, false, 2.0)
	draw_colored_polygon(PackedVector2Array([c + Vector2(-12, -3), c + Vector2(0, -13), c + Vector2(12, -3)]), Color("b0502e") if ink == INK else ink)
	draw_rect(Rect2(c + Vector2(-2, 3), Vector2(4, 6)), ink)


func _tower(c: Vector2, ink: Color) -> void:
	var stone := Color("a8a198") if ink == INK else FACE.darkened(0.3)
	draw_rect(Rect2(c + Vector2(-8, -8), Vector2(16, 22)), stone)
	draw_rect(Rect2(c + Vector2(-8, -8), Vector2(16, 22)), ink, false, 2.0)
	for i in 3:
		draw_rect(Rect2(c + Vector2(-8 + i * 6, -13), Vector2(4, 5)), ink)
	draw_rect(Rect2(c + Vector2(-2.5, 6), Vector2(5, 8)), ink)


func _up_arrow(c: Vector2, col: Color) -> void:
	draw_line(c + Vector2(0, 9), c + Vector2(0, -3), col, 3.0)
	draw_colored_polygon(PackedVector2Array([c + Vector2(-6, -2), c + Vector2(0, -10), c + Vector2(6, -2)]), col)
