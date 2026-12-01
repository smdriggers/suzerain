extends Camera2D
## Pan with WASD / arrow keys or middle-mouse drag; zoom with the mouse wheel.

const PAN_SPEED := 700.0
const ZOOM_STEP := 1.1
const MIN_ZOOM := 0.4
const MAX_ZOOM := 2.5

var _dragging := false


func _process(delta: float) -> void:
	var dir := Vector2.ZERO
	if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT):
		dir.x -= 1
	if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT):
		dir.x += 1
	if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP):
		dir.y -= 1
	if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN):
		dir.y += 1
	if dir != Vector2.ZERO:
		# Use unscaled time so debug slow-motion doesn't slow the camera.
		var real_delta := delta / maxf(Engine.time_scale, 0.01)
		position += dir.normalized() * PAN_SPEED * real_delta / zoom.x
		_clamp()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_MIDDLE:
			_dragging = mb.pressed
		elif mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_UP:
			_set_zoom(zoom.x * ZOOM_STEP)
		elif mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_set_zoom(zoom.x / ZOOM_STEP)
	elif event is InputEventMouseMotion and _dragging:
		position -= (event as InputEventMouseMotion).relative / zoom.x
		_clamp()


func _set_zoom(z: float) -> void:
	z = clampf(z, MIN_ZOOM, MAX_ZOOM)
	zoom = Vector2(z, z)


func _clamp() -> void:
	var limit := Balance.MAP_RADIUS * Balance.HEX_SIZE * 1.8
	position = position.limit_length(limit)
