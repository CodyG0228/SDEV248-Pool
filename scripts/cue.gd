extends RigidBody3D

## Controls the pool cue: follows the camera behind the cue ball, supports WASD offset, and Spacebar charged strike.

signal charge_changed(ratio: float)
signal shot_finished

const CUE_TIP_LOCAL_Z: float = 0.736
const CUE_BALL_RADIUS: float = 0.0285
const TIP_STANDOFF: float = 0.035

@export_group("Physics")
@export_range(0.510, 0.595, 0.005) var cue_mass_kg: float = 0.550
@export var cue_friction: float = 0.30
@export var cue_bounce: float = 0.50

@export_group("Controls")
@export var move_speed: float = 0.65
@export var rotate_speed_deg: float = 90.0
@export var pitch_speed_deg: float = 35.0
@export var hover_height: float = 0.1025
@export var cue_tilt_deg: float = 3.5
@export var max_force: float = 220.0
@export var min_force: float = 30.0
@export var charge_rate: float = 1.15
@export var strike_duration: float = 0.45

var _charge_ratio: float = 0.0
var _is_charging: bool = false
var _is_striking: bool = false
var _strike_timer: float = 0.0
var _manual_offset: Vector3 = Vector3.ZERO
var _struck_ball_this_shot: bool = false
var _waiting_for_turn: bool = false
var _aim_yaw_deg: float = 180.0
var _aim_pitch_deg: float = 3.5

@onready var _cue_model: Node3D = $cue


func _ready() -> void:
	mass = clampf(cue_mass_kg, 0.510, 0.595)
	gravity_scale = 0.0
	freeze = true
	freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
	continuous_cd = true
	contact_monitor = true
	max_contacts_reported = 4
	collision_layer = 4
	collision_mask = 2

	if physics_material_override == null:
		var mat := PhysicsMaterial.new()
		mat.friction = cue_friction
		mat.bounce = cue_bounce
		physics_material_override = mat

	body_entered.connect(_on_body_entered)
	_build_trimesh_colliders()
	_apply_camera_follow_transform()


func _build_trimesh_colliders() -> void:
	for child in get_children():
		if child is CollisionShape3D:
			child.queue_free()

	if _cue_model == null:
		return

	var mesh_instances: Array[MeshInstance3D] = []
	_collect_meshes(_cue_model, mesh_instances)

	for mi in mesh_instances:
		if mi.mesh == null:
			continue
		var trimesh: ConcavePolygonShape3D = mi.mesh.create_trimesh_shape()
		var faces: PackedVector3Array = trimesh.get_faces()
		var rel_xform: Transform3D = global_transform.affine_inverse() * mi.global_transform
		for i in range(faces.size()):
			faces[i] = rel_xform * faces[i]
		trimesh.set_faces(faces)

		var col := CollisionShape3D.new()
		col.name = mi.name + "_TrimeshCollider"
		col.shape = trimesh
		add_child(col)


func _collect_meshes(node: Node, out: Array[MeshInstance3D]) -> void:
	for child in node.get_children():
		if child is MeshInstance3D:
			out.append(child)
		_collect_meshes(child, out)


func _physics_process(delta: float) -> void:
	if _waiting_for_turn:
		return

	if _is_striking:
		_strike_timer -= delta
		if not _struck_ball_this_shot:
			_check_tip_hit()
		if _struck_ball_this_shot or _strike_timer <= 0.0:
			_end_strike()
		return

	_handle_movement(delta)
	_handle_rotation(delta)
	_handle_charge(delta)

	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	_apply_camera_follow_transform()


func _handle_rotation(delta: float) -> void:
	var yaw_input := 0.0
	if Input.is_key_pressed(KEY_LEFT):
		yaw_input += 1.0
	if Input.is_key_pressed(KEY_RIGHT):
		yaw_input -= 1.0

	var pitch_input := 0.0
	if Input.is_key_pressed(KEY_UP):
		pitch_input += 1.0
	if Input.is_key_pressed(KEY_DOWN):
		pitch_input -= 1.0

	if yaw_input != 0.0:
		_aim_yaw_deg += rotate_speed_deg * yaw_input * delta
	elif Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT):
		_sync_yaw_to_camera()

	if pitch_input != 0.0:
		_aim_pitch_deg = clampf(_aim_pitch_deg + pitch_speed_deg * pitch_input * delta, 0.0, 35.0)


func _sync_yaw_to_camera() -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var anchor_pos := Vector3(0.0, hover_height, 0.65)
	var cue_ball := get_tree().get_first_node_in_group("cue_ball") as Node3D
	if cue_ball != null:
		anchor_pos = Vector3(cue_ball.global_position.x, hover_height, cue_ball.global_position.z)
	var cam_to_ball := Vector3(anchor_pos.x - cam.global_position.x, 0.0, anchor_pos.z - cam.global_position.z)
	if cam_to_ball.length_squared() > 0.0001:
		var dir := cam_to_ball.normalized()
		_aim_yaw_deg = rad_to_deg(atan2(dir.x, dir.z))


func _handle_movement(delta: float) -> void:
	var move_input := Vector2.ZERO
	if Input.is_key_pressed(KEY_W):
		move_input.y -= 1.0
	if Input.is_key_pressed(KEY_S):
		move_input.y += 1.0
	if Input.is_key_pressed(KEY_A):
		move_input.x -= 1.0
	if Input.is_key_pressed(KEY_D):
		move_input.x += 1.0

	if move_input != Vector2.ZERO:
		move_input = move_input.normalized()
		var move_dir := Vector3(move_input.x, 0.0, move_input.y)
		var cam := get_viewport().get_camera_3d()
		if cam != null:
			var cam_forward := Vector3(-cam.global_transform.basis.z.x, 0.0, -cam.global_transform.basis.z.z).normalized()
			var cam_right := Vector3(cam.global_transform.basis.x.x, 0.0, cam.global_transform.basis.x.z).normalized()
			if cam_forward.length_squared() > 0.001 and cam_right.length_squared() > 0.001:
				move_dir = (cam_right * move_input.x + cam_forward * (-move_input.y)).normalized()

		_manual_offset += move_dir * move_speed * delta
		_manual_offset.y = 0.0


func _handle_charge(delta: float) -> void:
	if Input.is_key_pressed(KEY_SPACE):
		_is_charging = true
		_charge_ratio = clampf(_charge_ratio + charge_rate * delta, 0.0, 1.0)
		charge_changed.emit(_charge_ratio)
	elif _is_charging:
		_release_strike()


func _release_strike() -> void:
	_is_charging = false
	var applied_force: float = clampf(_charge_ratio * max_force, min_force, max_force)
	_charge_ratio = 0.0
	charge_changed.emit(0.0)

	freeze = false
	_is_striking = true
	_struck_ball_this_shot = false
	_strike_timer = strike_duration

	# Move along the cue's actual angled forward direction (yaw + pitch).
	var strike_dir := global_transform.basis.z.normalized()
	apply_central_force(strike_dir * applied_force)


func _end_strike() -> void:
	_is_striking = false
	_waiting_for_turn = true
	_manual_offset = Vector3.ZERO
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	visible = false
	freeze = true
	collision_layer = 0
	collision_mask = 0
	shot_finished.emit()


func start_next_turn() -> void:
	_waiting_for_turn = false
	freeze = true
	freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
	collision_layer = 4
	collision_mask = 2
	_manual_offset = Vector3.ZERO
	_apply_camera_follow_transform()
	visible = true


func _apply_camera_follow_transform() -> void:
	var anchor_pos := Vector3(0.0, hover_height, 0.65)
	var cue_ball := get_tree().get_first_node_in_group("cue_ball") as Node3D
	if cue_ball != null:
		anchor_pos = Vector3(cue_ball.global_position.x, hover_height, cue_ball.global_position.z)

	var yaw := deg_to_rad(_aim_yaw_deg)
	var cue_basis := Basis.from_euler(Vector3(deg_to_rad(_aim_pitch_deg), yaw, 0.0), EULER_ORDER_YXZ)

	var pullback := _charge_ratio * 0.12 if _is_charging else 0.0
	var tip_world_pos := anchor_pos - cue_basis.z * (CUE_BALL_RADIUS + TIP_STANDOFF + pullback) + _manual_offset
	var cue_origin := tip_world_pos - cue_basis.z * CUE_TIP_LOCAL_Z

	global_transform = Transform3D(cue_basis, cue_origin)


func get_aim_yaw_deg() -> float:
	return _aim_yaw_deg


func _on_body_entered(body: Node) -> void:
	if _is_striking and body.is_in_group("cue_ball"):
		_struck_ball_this_shot = true


func _check_tip_hit() -> void:
	var tip_world := to_global(Vector3(0.0, 0.0, CUE_TIP_LOCAL_Z))
	var cue_ball := get_tree().get_first_node_in_group("cue_ball") as RigidBody3D
	if cue_ball == null:
		return

	var hit_radius := 0.038
	if tip_world.distance_to(cue_ball.global_position) <= hit_radius:
		_struck_ball_this_shot = true
		var speed := linear_velocity.length()
		if speed > 0.01:
			var e := 0.85
			var reduced_mass := (mass * cue_ball.mass) / (mass + cue_ball.mass)
			var impulse_mag := (1.0 + e) * reduced_mass * speed
			var dir := global_transform.basis.z.normalized()
			cue_ball.apply_central_impulse(dir * impulse_mag)
			linear_velocity *= 0.25
