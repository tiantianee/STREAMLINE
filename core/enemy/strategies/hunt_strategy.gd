class_name HuntStrategy
extends Resource
## Base strategy for computing movement velocity toward a target position.


func compute_velocity(
	_current_pos: Vector2,
	_target_pos: Vector2,
	_speed: float,
	_stop_distance: float
) -> Vector2:
	return Vector2.ZERO
