extends Camera3D

@export var target_position: Vector3 = Vector3(0.0, 0.1025, 0.65)
@export var orbit_sensitivity: float = 0.30
@export var arrow_orbit_speed: float = 90.0
@export var pan_sensitivity: float = 0.0025
@export var zoom_step: float = 0.18
@export var min_distance: float = 0.45
@export var max_distance: float = 3.50
@export var min_pitch_deg: float = 8.0
@export var max_pitch_deg: float = 85.0
@export var smoothing: float = 12.0

var follow_cue_ball: bool = true

var _yaw_deg: float = 0.0
var _pitch_deg: float = 14.0
var _distance: float = 1.05

var _target_yaw_deg: float = 0.0
var _target_pitch_deg: float = 14.0
var _target_distance: float = 1.05
var _desired_target: Vector3 = Vector3(0.0, 0.1025, 0.65)


func _ready() -> void:
	_desired_target = target_position
	_update_camera_transform(1.0)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		if Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT):
			_target_yaw_deg -= event.relative.x * orbit_sensitivity
			_target_pitch_deg = clampf(
				_target_pitch_deg + event.relative.y * orbit_sensitivity,
				min_pitch_deg,
				max_pitch_deg
			)
		elif Input.is_mouse_button_pressed(MOUSE_BUTTON_MIDDLE):
			follow_cue_ball = false
			var flat_right := Vector3(global_transform.basis.x.x, 0.0, global_transform.basis.x.z).normalized()
			var flat_forward := Vector3(-global_transform.basis.z.x, 0.0, -global_transform.basis.z.z).normalized()
			var pan_scale := pan_sensitivity * _distance
			_desired_target -= flat_right * event.relative.x * pan_scale
			_desired_target += flat_forward * event.relative.y * pan_scale
			_desired_target.x = clampf(_desired_target.x, -1.0, 1.0)
			_desired_target.z = clampf(_desired_target.z, -1.6, 1.6)

	elif event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			_target_distance = clampf(_target_distance - zoom_step, min_distance, max_distance)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_target_distance = clampf(_target_distance + zoom_step, min_distance, max_distance)

	elif event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_F:
			follow_cue_ball = true
			_target_pitch_deg = 14.0
			_target_distance = 1.05
		elif event.keycode == KEY_R:
			follow_cue_ball = false
			_desired_target = Vector3(0.0, 0.10, 0.0)
			_target_yaw_deg = 0.0
			_target_pitch_deg = 42.0
			_target_distance = 2.65


func _process(delta: float) -> void:
	if follow_cue_ball:
		var cue_ball := get_tree().get_first_node_in_group("cue_ball") as Node3D
		if cue_ball != null:
			_desired_target = Vector3(cue_ball.global_position.x, 0.1025, cue_ball.global_position.z)

		# Follow the cue's yaw when aiming with Left/Right arrow keys.
		if Input.is_key_pressed(KEY_LEFT) or Input.is_key_pressed(KEY_RIGHT):
			var cue := get_parent().get_node_or_null("Cue")
			if cue != null and cue.has_method("get_aim_yaw_deg"):
				_target_yaw_deg = cue.get_aim_yaw_deg() - 180.0

	var weight := clampf(smoothing * delta, 0.0, 1.0)
	_update_camera_transform(weight)


func _update_camera_transform(weight: float) -> void:
	_yaw_deg = lerpf(_yaw_deg, _target_yaw_deg, weight)
	_pitch_deg = lerpf(_pitch_deg, _target_pitch_deg, weight)
	_distance = lerpf(_distance, _target_distance, weight)
	target_position = target_position.lerp(_desired_target, weight)

	var yaw_rad := deg_to_rad(_yaw_deg)
	var pitch_rad := deg_to_rad(_pitch_deg)

	var offset := Vector3(
		_distance * cos(pitch_rad) * sin(yaw_rad),
		_distance * sin(pitch_rad),
		_distance * cos(pitch_rad) * cos(yaw_rad)
	)

	global_position = target_position + offset
	look_at(target_position, Vector3.UP)
