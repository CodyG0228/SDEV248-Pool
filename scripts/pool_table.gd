extends RigidBody3D


@export var table_friction: float = 0.25
@export var table_bounce: float = 0.75


func _ready() -> void:
	freeze = true
	freeze_mode = RigidBody3D.FREEZE_MODE_STATIC
	collision_layer = 1
	collision_mask = 2

	if physics_material_override == null:
		var mat := PhysicsMaterial.new()
		mat.friction = table_friction
		mat.bounce = table_bounce
		physics_material_override = mat

	_build_trimesh_colliders()


func _build_trimesh_colliders() -> void:
	for child in get_children():
		if child is CollisionShape3D:
			child.queue_free()

	var mesh_instances: Array[MeshInstance3D] = []
	_collect_meshes(self, mesh_instances)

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
