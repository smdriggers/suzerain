class_name Fx
extends Node2D
## Short-lived visual effects: hit sparks, death puffs, castle-fall rings.

enum Kind { SPARK, PUFF, RING }

var kind: int = Kind.PUFF
var color := Color.WHITE
var life := 0.4
var _t := 0.0
var _angle := 0.0


func _ready() -> void:
	_angle = randf() * TAU


func _process(delta: float) -> void:
	_t += delta
	if _t >= life:
		queue_free()
	else:
		queue_redraw()


func _draw() -> void:
	var k := _t / life
	match kind:
		Kind.SPARK:
			for i in 4:
				var d := Vector2.from_angle(_angle + i * TAU / 4.0)
				draw_line(d * (2.0 + 6.0 * k), d * (5.0 + 9.0 * k), Color(1, 0.95, 0.7, 1.0 - k), 1.5)
		Kind.PUFF:
			draw_circle(Vector2.ZERO, 4.0 + 8.0 * k, Color(color, 0.35 * (1.0 - k)))
			draw_arc(Vector2.ZERO, 6.0 + 12.0 * k, 0.0, TAU, 16, Color(color.lightened(0.3), 1.0 - k), 2.0)
		Kind.RING:
			draw_arc(Vector2.ZERO, 10.0 + 60.0 * k, 0.0, TAU, 32, Color(1, 0.6, 0.3, 1.0 - k), 4.0)
			draw_circle(Vector2.ZERO, 20.0 * (1.0 - k), Color(0.2, 0.2, 0.2, 0.5 * (1.0 - k)))
