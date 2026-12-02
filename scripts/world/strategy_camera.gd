extends Node3D
## 斜45°策略俯视镜头（WASD平移、中键拖拽、滚轮缩放、Q/E旋转）

@export var pan_speed: float = 12.0
@export var zoom_min: float = 8.0
@export var zoom_max: float = 24.0

var _target_pos: Vector3 = Vector3.ZERO
var _zoom: float = 14.5
var _yaw: float = 0.0
var _dragging: bool = false
var _cam: Camera3D


func _ready() -> void:
	_cam = Camera3D.new()
	_cam.name = "Camera3D"
	_cam.fov = 46.0
	_cam.near = 0.2
	_cam.far = 160.0
	add_child(_cam)
	_apply_transform(1.0)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP:
			_zoom = clamp(_zoom - 1.3, zoom_min, zoom_max)
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_zoom = clamp(_zoom + 1.3, zoom_min, zoom_max)
		elif mb.button_index == MOUSE_BUTTON_MIDDLE or mb.button_index == MOUSE_BUTTON_RIGHT:
			_dragging = mb.pressed
	elif event is InputEventMouseMotion and _dragging:
		var mm := event as InputEventMouseMotion
		var right := Vector3(cos(_yaw), 0.0, -sin(_yaw))
		var fwd := Vector3(-sin(_yaw), 0.0, -cos(_yaw))
		_target_pos -= right * mm.relative.x * 0.025
		_target_pos += fwd * mm.relative.y * 0.025
		_target_pos.x = clamp(_target_pos.x, -10.0, 10.0)
		_target_pos.z = clamp(_target_pos.z, -10.0, 10.0)


func _process(delta: float) -> void:
	var move := Vector3.ZERO
	if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP):
		move.z -= 1.0
	if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN):
		move.z += 1.0
	if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT):
		move.x -= 1.0
	if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT):
		move.x += 1.0
	if Input.is_key_pressed(KEY_Q):
		_yaw -= 1.1 * delta
	if Input.is_key_pressed(KEY_E):
		_yaw += 1.1 * delta

	if move.length_squared() > 0.01:
		move = move.normalized().rotated(Vector3.UP, _yaw)
		_target_pos += move * pan_speed * delta
		_target_pos.x = clamp(_target_pos.x, -10.0, 10.0)
		_target_pos.z = clamp(_target_pos.z, -10.0, 10.0)

	_apply_transform(clamp(delta * 8.0, 0.0, 1.0))


func _apply_transform(weight: float) -> void:
	global_position = global_position.lerp(_target_pos, weight)
	var offset := Vector3(0.0, _zoom * 0.82, _zoom * 0.72).rotated(Vector3.UP, _yaw)
	_cam.position = offset
	_cam.look_at(global_position, Vector3.UP)


func get_camera() -> Camera3D:
	return _cam
