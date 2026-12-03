class_name PileView
extends Control
## The draw pile (card backs) or the discard pile (the last card face up), with a count.

const SIZE := Vector2(80, 150)
const CARD := Vector2(72, 98)
const BACK := Color("5a2e2e")
const BACK_EDGE := Color("f2d36b")
const INK := Color("2b2118")
const PARCHMENT := Color("e8dcc0")

## The draw pile was clicked (to buy a card).
signal pressed

var is_draw := true
var count := 0
## Top of the discard pile (null when empty or for the draw pile).
var top: Card = null
## What the draw pile offers right now ("Take 2 free", "+1 for 5g"), or "".
var offer := ""
## The discard pile's top card, drawn as a shrunken card face.
var _face: CardView


func _init(draw_pile: bool) -> void:
	is_draw = draw_pile
	custom_minimum_size = SIZE
	mouse_filter = Control.MOUSE_FILTER_PASS
	tooltip_text = ("Draw pile: each build phase brings %d free cards.\nClick it (or press C) to take them; after those, more cost %d gold each, up to your hand limit." % [Balance.DRAW_PER_PHASE, Balance.DRAW_COST]) if draw_pile \
		else "Discard pile: played and discarded cards, and calamities. It is shuffled back in when the draw pile runs out."


func set_state(n: int, top_card: Card, offer_text := "") -> void:
	if n == count and top_card == top and offer_text == offer:
		return
	count = n
	top = top_card
	offer = offer_text
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if offer != "" else Control.CURSOR_ARROW
	_show_top()
	queue_redraw()


## The top discard as a real card face, scaled to the pile (as a card flying here is).
func _show_top() -> void:
	if _face != null and (top == null or _face.card != top):
		_face.queue_free()
		_face = null
	if top == null or _face != null:
		return
	_face = CardView.new()
	_face.setup(top, 0, false, true)
	_face.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_face.tooltip_text = ""
	_face.position = Vector2((SIZE.x - CARD.x) * 0.5, 8)
	_face.size = CardView.SIZE
	_face.scale = CARD / CardView.SIZE
	add_child(_face)


func _gui_input(event: InputEvent) -> void:
	if is_draw and event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		pressed.emit()
		accept_event()


## Where a card lands on (or leaves) this pile, in screen coordinates.
func card_rect() -> Rect2:
	return Rect2(global_position + Vector2((SIZE.x - CARD.x) * 0.5, 8), CARD)


func _draw() -> void:
	var font := get_theme_default_font()
	var r := Rect2(Vector2((SIZE.x - CARD.x) * 0.5, 8), CARD)
	if count == 0:
		_card_shape(r, Color(1, 1, 1, 0.06), Color(1, 1, 1, 0.25))
	elif is_draw:
		# A few backs stacked, deeper for a bigger pile.
		var layers := clampi(ceili(count / 10.0), 1, 4)
		for i in range(layers - 1, -1, -1):
			draw_back(self, r.position + Vector2(-i * 2.0, i * 2.5) + Vector2(layers - 1, 0) * 1.5, CARD)
	else:
		for i in range(mini(count, 3) - 1, 0, -1):
			_card_shape(Rect2(r.position + Vector2(i * 2.0, i * 2.5), CARD), PARCHMENT.darkened(0.3), INK)
		if top == null:
			_card_shape(r, PARCHMENT.darkened(0.08), INK)
	if offer != "":
		draw_rect(r.grow(3), BACK_EDGE, false, 2.0)
		draw_string(font, Vector2(0, SIZE.y - 24), offer, HORIZONTAL_ALIGNMENT_CENTER, SIZE.x, 12, BACK_EDGE)
	var label := ("Draw %d" if is_draw else "Discard %d") % count
	draw_string(font, Vector2(0, SIZE.y - 6), label, HORIZONTAL_ALIGNMENT_CENTER, SIZE.x, 13, PARCHMENT)


func _card_shape(r: Rect2, fill: Color, edge: Color) -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = fill
	sb.border_color = edge
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(6)
	draw_style_box(sb, r)


## A card back: dark red with a gold border and a diamond, on any canvas item.
static func draw_back(ci: CanvasItem, pos: Vector2, size: Vector2) -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = BACK
	sb.border_color = BACK_EDGE
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(6)
	ci.draw_style_box(sb, Rect2(pos, size))
	var c := pos + size * 0.5
	var d := minf(size.x, size.y) * 0.22
	ci.draw_colored_polygon(PackedVector2Array([c + Vector2(0, -d * 1.3), c + Vector2(d, 0), c + Vector2(0, d * 1.3), c + Vector2(-d, 0)]), BACK_EDGE.darkened(0.2))
	ci.draw_colored_polygon(PackedVector2Array([c + Vector2(0, -d * 0.7), c + Vector2(d * 0.55, 0), c + Vector2(0, d * 0.7), c + Vector2(-d * 0.55, 0)]), BACK)
