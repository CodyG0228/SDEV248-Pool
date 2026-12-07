extends Area3D


signal cue_ball_pocketed
signal ball_pocketed(ball_name: String)


func _ready() -> void:
	collision_layer = 0
	collision_mask = 2
	monitoring = true
	body_entered.connect(_on_body_entered)


func _on_body_entered(body: Node3D) -> void:
	if not (body is RigidBody3D):
		return

	if body.is_in_group("cue_ball"):
		body.queue_free()
		cue_ball_pocketed.emit()
	elif body.is_in_group("balls"):
		ball_pocketed.emit(body.name)
		body.queue_free()
