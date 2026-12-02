class_name Improvement
extends Node2D
## A built improvement on a tile. Enemies on their way to a castle stop to wreck any
## improvement they pass; at 0 HP it is destroyed and its effects are gone.

signal destroyed(imp: Improvement)

const RADIUS := 10.0
const BADGES := {
	"church": "Ch", "agriculture": "Ag", "smithy": "Sm", "armorer": "Ar",
	"mine": "Mi", "lumber_camp": "Lc", "reliquary": "Re",
}
const PARCHMENT := Color("e8dcc0")
const INK := Color("2b2118")

var hex := Vector2i.ZERO
var id := ""
var max_hp := Balance.IMPROVEMENT_HP
var hp := Balance.IMPROVEMENT_HP
var alive := true
var _flash := 0.0


func take_damage(amount: float) -> void:
	if not alive:
		return
	hp = maxf(0.0, hp - amount)
	_flash = 0.12
	queue_redraw()
	if hp <= 0.0:
		alive = false
		destroyed.emit(self)


func repair(fraction: float) -> void:
	hp = minf(max_hp, hp + max_hp * fraction)
	queue_redraw()


func _process(delta: float) -> void:
	if _flash > 0.0:
		_flash -= delta
		queue_redraw()


func _draw() -> void:
	var face := PARCHMENT.lerp(Color("ff8a6a"), 0.6) if _flash > 0.0 else PARCHMENT
	draw_circle(Vector2.ZERO, 9.0, face)
	draw_arc(Vector2.ZERO, 9.0, 0.0, TAU, 16, INK, 1.5)
	draw_string(ThemeDB.fallback_font, Vector2(-9, 4), BADGES.get(id, "?"), HORIZONTAL_ALIGNMENT_CENTER, 18, 10, INK)
	if hp < max_hp:
		draw_rect(Rect2(-10, -15, 20, 3), Color(0, 0, 0, 0.6))
		draw_rect(Rect2(-10, -15, 20 * hp / max_hp, 3), Color("e0a040"))
