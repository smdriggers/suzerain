class_name CameraRig
extends Camera3D
## Angled strategy camera over the map. Pan with WASD / arrow keys or middle-mouse drag;
## zoom with the mouse wheel (moves the camera in and out along its view line).

const PITCH_DEG := 55.0
const PAN_SPEED := 17.0
const ZOOM_STEP := 1.1
const MIN_DISTANCE := 7.0
const MAX_DISTANCE := 42.0
const START_DISTANCE := 17.0

## Point on the ground (world units) the camera looks at.
var focus := Vector3.ZERO
var distance := START_DISTANCE

var _dragging := false


func _ready() -> void:
	# You can still look around the map while the game is paused.
	process_mode = Node.PROCESS_MODE_ALWAYS
	fov = 40.0
	near = 0.1
	far = 200.0
	_apply()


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
		var step := dir.normalized() * PAN_SPEED * real_delta * distance / START_DISTANCE
		focus += Vector3(step.x, 0, step.y)
		_apply()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_MIDDLE:
			_dragging = mb.pressed
		elif mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_UP:
			distance = clampf(distance / ZOOM_STEP, MIN_DISTANCE, MAX_DISTANCE)
			_apply()
		elif mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			distance = clampf(distance * ZOOM_STEP, MIN_DISTANCE, MAX_DISTANCE)
			_apply()
	elif event is InputEventMouseMotion and _dragging:
		# Keep the ground point under the cursor under the cursor.
		var mm := event as InputEventMouseMotion
		var before := _ground(mm.position - mm.relative)
		var after := _ground(mm.position)
		if before != Vector3.INF and after != Vector3.INF:
			focus += before - after
			_apply()


## The map position (2D game coordinates) under a screen point; Vector2.INF if the
## ray misses the ground.
func ground_point(screen: Vector2) -> Vector2:
	var p := _ground(screen)
	return Vector2.INF if p == Vector3.INF else View3D.to2(p)


## Where a map position (at `height` world units up) appears on screen.
func screen_point(map_pos: Vector2, height := 0.0) -> Vector2:
	return unproject_position(View3D.to3(map_pos, height))


func is_visible_point(map_pos: Vector2, height := 0.0) -> bool:
	return not is_position_behind(View3D.to3(map_pos, height))


func _ground(screen: Vector2) -> Vector3:
	var origin := project_ray_origin(screen)
	var normal := project_ray_normal(screen)
	if absf(normal.y) < 0.0001:
		return Vector3.INF
	var t := -origin.y / normal.y
	return Vector3.INF if t < 0.0 else origin + normal * t


func _apply() -> void:
	var limit := Balance.MAP_RADIUS * 1.8
	var flat := Vector2(focus.x, focus.z).limit_length(limit)
	focus = Vector3(flat.x, 0, flat.y)
	var pitch := deg_to_rad(PITCH_DEG)
	position = focus + Vector3(0, sin(pitch), cos(pitch)) * distance
	look_at(focus, Vector3.UP)
