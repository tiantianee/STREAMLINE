class_name DirectChaseStrategy
extends HuntStrategy
## Moves straight toward the target and stops once within `stop_distance`.


func compute_velocity(
	current_pos: Vector2,
	target_pos: Vector2,
	speed: float,
	stop_distance: float
) -> Vector2:
	var offset := target_pos - current_pos
	if offset.length_squared() <= stop_distance * stop_distance:
		return Vector2.ZERO
	return offset.normalized() * speed
