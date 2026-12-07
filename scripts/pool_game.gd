extends Node3D


const BALL_RADIUS: float = 0.0285
const BALL_REST_Y: float = 0.1025
const CUE_BALL_SPAWN: Vector3 = Vector3(0.0, BALL_REST_Y, 0.65)

@export var six_balls_scene: PackedScene = preload("res://assets/six.blend")

var _awaiting_turn_end: bool = false
var _settle_timer: float = 0.0
var _turn_elapsed: float = 0.0

var _cue_ball_spawn_pos: Vector3 = CUE_BALL_SPAWN
var _cue_ball_mass: float = 0.170
var _cue_ball_radius: float = BALL_RADIUS
var _cue_ball_physics_mat: PhysicsMaterial

@onready var _balls_container: Node3D = $Balls
@onready var _pockets_container: Node3D = $Pockets
@onready var _cue: RigidBody3D = $Cue
@onready var _power_bar: ProgressBar = $HUD/MarginContainer/VBoxContainer/PowerBar


func _ready() -> void:
	_setup_scene_balls()
	_cache_cue_ball_settings()

	for pocket in _pockets_container.get_children():
		if pocket.has_signal("cue_ball_pocketed"):
			pocket.cue_ball_pocketed.connect(_on_cue_ball_pocketed)

	if _cue != null:
		if _cue.has_signal("charge_changed"):
			_cue.charge_changed.connect(_on_cue_charge_changed)
		if _cue.has_signal("shot_finished"):
			_cue.shot_finished.connect(_on_shot_finished)


func _physics_process(delta: float) -> void:
	if not _awaiting_turn_end:
		return

	_turn_elapsed += delta
	var cue_ball := get_tree().get_first_node_in_group("cue_ball") as RigidBody3D
	if cue_ball == null:
		_settle_timer = 0.0
		return

	var all_settled := true
	if _turn_elapsed < 10.0:
		for child in _balls_container.get_children():
			var ball := child as RigidBody3D
			if ball == null:
				continue
			if ball.linear_velocity.length() > 0.025 or ball.angular_velocity.length() > 0.08:
				all_settled = false
				break

	if all_settled:
		_settle_timer += delta
		if _settle_timer >= 0.35:
			for child in _balls_container.get_children():
				var ball := child as RigidBody3D
				if ball != null:
					ball.linear_velocity = Vector3.ZERO
					ball.angular_velocity = Vector3.ZERO
			_awaiting_turn_end = false
			if _cue != null and _cue.has_method("start_next_turn"):
				_cue.start_next_turn()
	else:
		_settle_timer = 0.0


func _setup_scene_balls() -> void:
	var temp_instance := six_balls_scene.instantiate()
	var mesh_by_name := {}
	_collect_ball_meshes(temp_instance, mesh_by_name)

	for child in _balls_container.get_children():
		var body := child as RigidBody3D
		if body == null:
			continue

		if body.name == "CueBall":
			body.add_to_group("cue_ball")
		else:
			body.add_to_group("balls")
			if not _has_mesh_child(body) and mesh_by_name.has(body.name):
				var src_mesh := mesh_by_name[body.name] as MeshInstance3D
				src_mesh.get_parent().remove_child(src_mesh)
				src_mesh.position = Vector3.ZERO
				src_mesh.rotation = Vector3.ZERO
				body.add_child(src_mesh)

	temp_instance.queue_free()


func _cache_cue_ball_settings() -> void:
	var cue_ball := get_tree().get_first_node_in_group("cue_ball") as RigidBody3D
	if cue_ball == null:
		return
	_cue_ball_spawn_pos = cue_ball.global_position
	_cue_ball_mass = cue_ball.mass
	_cue_ball_physics_mat = cue_ball.physics_material_override
	for child in cue_ball.get_children():
		if child is CollisionShape3D and child.shape is SphereShape3D:
			_cue_ball_radius = (child.shape as SphereShape3D).radius
			break


func _spawn_cue_ball() -> void:
	var body := RigidBody3D.new()
	body.name = "CueBall"
	body.mass = _cue_ball_mass
	body.physics_material_override = _cue_ball_physics_mat
	body.continuous_cd = true
	body.linear_damp = 0.35
	body.angular_damp = 0.45
	body.collision_layer = 2
	body.collision_mask = 1 | 2 | 4
	body.add_to_group("cue_ball")

	var col := CollisionShape3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = _cue_ball_radius
	col.shape = sphere
	body.add_child(col)

	var sphere_mesh := SphereMesh.new()
	sphere_mesh.radius = _cue_ball_radius
	sphere_mesh.height = _cue_ball_radius * 2.0
	var white_mat := StandardMaterial3D.new()
	white_mat.albedo_color = Color(0.96, 0.96, 0.94)
	white_mat.roughness = 0.15
	sphere_mesh.material = white_mat

	var mi := MeshInstance3D.new()
	mi.mesh = sphere_mesh
	body.add_child(mi)

	_balls_container.add_child(body)
	body.global_position = _cue_ball_spawn_pos


func _has_mesh_child(node: Node) -> bool:
	for child in node.get_children():
		if child is MeshInstance3D:
			return true
	return false


func _collect_ball_meshes(node: Node, out: Dictionary) -> void:
	for child in node.get_children():
		if child is MeshInstance3D:
			out[child.name] = child
		_collect_ball_meshes(child, out)


func _on_cue_ball_pocketed() -> void:
	get_tree().create_timer(0.5).timeout.connect(_spawn_cue_ball)


func _on_cue_charge_changed(ratio: float) -> void:
	if _power_bar != null:
		_power_bar.value = ratio * 100.0


func _on_shot_finished() -> void:
	_awaiting_turn_end = true
	_settle_timer = 0.0
	_turn_elapsed = 0.0
