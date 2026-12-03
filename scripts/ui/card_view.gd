class_name CardView
extends Button
## A card in the hand, drawn as a card face: title, art, and what it gives.

const SIZE := Vector2(118, 150)
const PARCHMENT := Color("e8dcc0")
const INK := Color("2b2118")
const KIND_COLORS := {
	Card.Kind.EVENT: Color("3d6b8e"),
	Card.Kind.CALAMITY: Color("8e2f2f"),
	Card.Kind.IMPROVEMENT: Color("7a5a2e"),
}
const KIND_LABELS := {
	Card.Kind.EVENT: "Event",
	Card.Kind.CALAMITY: "Calamity",
	Card.Kind.IMPROVEMENT: "Improvement",
}
const TRAIT_COLORS := {
	"marshal": Color("8e3b3b"),
	"castellan": Color("5a5f6b"),
	"captain": Color("b0752a"),
	"herald": Color("3b6e8e"),
	"steward": Color("4d7a3d"),
	"bishop": Color("6b4a8e"),
	"banneret": Color("a8892f"),
	"woodsman": Color("2f6b45"),
	"sergeant": Color("6e5a45"),
	"prospector": Color("7a7f87"),
	"pathfinder": Color("3e8a86"),
}

var card: Card
var hotkey := 0
var _hovered := false


func setup(c: Card, key: int, is_selected: bool, enabled: bool) -> void:
	card = c
	hotkey = key
	text = ""
	toggle_mode = true
	focus_mode = Control.FOCUS_NONE
	custom_minimum_size = SIZE
	set_pressed_no_signal(is_selected)
	disabled = not enabled
	tooltip_text = _tooltip()
	flat = true
	mouse_entered.connect(_set_hover.bind(true))
	mouse_exited.connect(_set_hover.bind(false))
	toggled.connect(func(_on: bool): queue_redraw())


func _set_hover(on: bool) -> void:
	_hovered = on
	queue_redraw()


func _draw() -> void:
	if card == null:
		return
	var lift := -8.0 if button_pressed else (-3.0 if _hovered and not disabled else 0.0)
	var r := Rect2(Vector2(2, 2 + lift), size - Vector2(4, 4))
	var font := get_theme_default_font()
	var dim := 0.55 if disabled else 1.0
	var face := PARCHMENT if card.kind == Card.Kind.CHARACTER else (Terrain.COLORS[card.terrain] as Color).lerp(PARCHMENT, 0.55)
	face = face.darkened(1.0 - dim)

	# Body
	draw_rect(Rect2(r.position + Vector2(3, 4), r.size), Color(0, 0, 0, 0.35))
	_round_rect(r, face)
	var border := Color("f2d36b") if button_pressed else INK.lerp(face, 0.3)
	_round_rect_outline(r, border, 3.0 if button_pressed else 1.5)

	# Hotkey badge (none on cards in flight)
	if hotkey > 0:
		draw_circle(r.position + Vector2(12, 12), 8.0, INK)
		draw_string(font, r.position + Vector2(4, 16), str(hotkey), HORIZONTAL_ALIGNMENT_CENTER, 16, 12, PARCHMENT)

	# Title
	draw_string(font, r.position + Vector2(22, 17), card.title(), HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 26, 14, INK)

	# Art window
	var art := Rect2(r.position + Vector2(8, 26), Vector2(r.size.x - 16, 62))
	if card.kind == Card.Kind.LAND:
		draw_rect(art, (Terrain.COLORS[card.terrain] as Color).darkened(1.0 - dim))
		Terrain.draw_art(self, card.terrain, art.get_center(), 1.05, card.terrain * 31 + 5)
	elif card.kind != Card.Kind.CHARACTER:
		var kc: Color = KIND_COLORS[card.kind]
		draw_rect(art, kc.darkened(0.25 + (1.0 - dim)))
		draw_string(font, art.position + Vector2(0, 24), KIND_LABELS[card.kind], HORIZONTAL_ALIGNMENT_CENTER, art.size.x, 13, PARCHMENT)
		if card.playable_anytime():
			draw_string(font, art.position + Vector2(0, 46), "Any time",
				HORIZONTAL_ALIGNMENT_CENTER, art.size.x, 10, Color("f2d36b").darkened(1.0 - dim))
		if card.kind == Card.Kind.IMPROVEMENT:
			draw_string(font, art.position + Vector2(0, 46), "%dg, owner pays" % card.info()["cost"],
				HORIZONTAL_ALIGNMENT_CENTER, art.size.x, 11, PARCHMENT.darkened(0.15))
	else:
		var tc: Color = TRAIT_COLORS.get(card.trait_id, Color.GRAY)
		draw_rect(art, tc.darkened(0.35 + (1.0 - dim)))
		_draw_crest(art.get_center(), tc.lightened(0.15).darkened(1.0 - dim), card.character_name.get_slice(" ", card.character_name.get_slice_count(" ") - 1).substr(0, 1))
	draw_rect(art, INK, false, 1.0)

	# Footer text
	var y := art.end.y + 15.0
	if card.kind == Card.Kind.LAND:
		draw_string(font, Vector2(r.position.x + 8, y), "Troops " + Card.quota_text(card.terrain), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, INK)
		draw_string(font, Vector2(r.position.x + 8, y + 15), "+%d gold" % Balance.TERRAIN_MONEY[card.terrain], HORIZONTAL_ALIGNMENT_LEFT, -1, 12, INK)
		if card.terrain == Terrain.Type.MOUNTAINS:
			draw_string(font, Vector2(r.position.x + 8, y + 30), "Blocks movement", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, INK.lightened(0.3))
		else:
			var unit_name := _favoured_unit(card.terrain)
			draw_string(font, Vector2(r.position.x + 8, y + 30), "%s fight better" % unit_name, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, INK.lightened(0.3))
	elif card.kind != Card.Kind.CHARACTER:
		draw_multiline_string(font, Vector2(r.position.x + 8, y), card.face_text(), HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 14, 11, 3, INK)
	else:
		draw_string(font, Vector2(r.position.x + 8, y), card.trait_id.capitalize(), HORIZONTAL_ALIGNMENT_LEFT, -1, 13, INK)
		var desc: String = Balance.TRAITS[card.trait_id]
		draw_multiline_string(font, Vector2(r.position.x + 8, y + 15), desc, HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 14, 11, 2, INK.lightened(0.3))


func _draw_crest(c: Vector2, col: Color, initial: String) -> void:
	var shield := PackedVector2Array([
		c + Vector2(-18, -22), c + Vector2(18, -22), c + Vector2(18, 4), c + Vector2(0, 24), c + Vector2(-18, 4)])
	draw_colored_polygon(shield, col)
	shield.append(shield[0])
	draw_polyline(shield, INK, 2.0)
	var font := get_theme_default_font()
	draw_string(font, c + Vector2(-18, 9), initial, HORIZONTAL_ALIGNMENT_CENTER, 36, 24, PARCHMENT)


func _favoured_unit(terrain: int) -> String:
	for t in Balance.UNITS:
		if Balance.UNITS[t]["terrain"] == terrain:
			return Balance.UNITS[t]["name"] + "s"
	return ""


func _tooltip() -> String:
	if card.kind == Card.Kind.LAND:
		var q: Dictionary = Balance.TERRAIN_QUOTA[card.terrain]
		return "%s land. Free. Play on an open hex touching known land.\nIts owner gets %d gold per phase, and it raises up to %d lights, %d heavies, %d knights." % [
			card.title(), Balance.TERRAIN_MONEY[card.terrain],
			q[Balance.UnitType.LIGHT], q[Balance.UnitType.HEAVY], q[Balance.UnitType.KNIGHT]]
	if card.kind == Card.Kind.EVENT:
		return "%s (event). %s" % [card.title(), card.description()]
	if card.kind == Card.Kind.CALAMITY:
		return "%s (calamity). %s" % [card.title(), card.description()]
	if card.kind == Card.Kind.IMPROVEMENT:
		return "%s (improvement, %d gold paid by the tile's owner — a lord pays from their own gold).\n%s\nOne improvement per tile." % [
			card.title(), card.info()["cost"], card.description()]
	var cost := "Free." if card.play_cost() == 0 else "Costs %d gold." % card.play_cost()
	return "%s — %s. %s\nPlay on unowned land to seat them as a lord (with a castle),\nor on a lord's land: they become that lord's retainer and ride as a champion,\nor on one of your castles: they ride as your champion and the trait is yours.\nIf the champion dies, the trait is lost." % [
		card.character_name, Balance.TRAITS[card.trait_id], cost]


func _round_rect(r: Rect2, col: Color) -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = col
	sb.set_corner_radius_all(7)
	draw_style_box(sb, r)


func _round_rect_outline(r: Rect2, col: Color, width: float) -> void:
	var sb := StyleBoxFlat.new()
	sb.draw_center = false
	sb.border_color = col
	sb.set_border_width_all(int(width))
	sb.set_corner_radius_all(7)
	draw_style_box(sb, r)
