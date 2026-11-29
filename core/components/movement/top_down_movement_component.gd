extends MovementComponent
class_name TopDownMovementComponent
## Free 2D top-down movement with optional acceleration and friction.


@export var speed: float = 220.0
@export var use_acceleration: bool = true
@export var acceleration: float = 1800.0
@export var friction: float = 2200.0


func _physics_process(delta: float) -> void:
	var body := get_entity()
	if body == null:
		return

	var target_velocity := _move_input * speed
	if use_acceleration:
		if _move_input.length_squared() > 0.0:
			body.velocity = body.velocity.move_toward(target_velocity, acceleration * delta)
		else:
			body.velocity = body.velocity.move_toward(Vector2.ZERO, friction * delta)
	else:
		body.velocity = target_velocity

	body.move_and_slide()
