class_name ZigZagChaseStrategy
extends HuntStrategy
## Chases the target with a lateral sine-wave weave and stops within `stop_distance`.

@export var amplitude: float = 0.55
@export var frequency: float = 8.0


func compute_velocity(
	current_pos: Vector2,
	target_pos: Vector2,
	speed: float,
	stop_distance: float
) -> Vector2:
	var offset := target_pos - current_pos
	if offset.length_squared() <= stop_distance * stop_distance:
		return Vector2.ZERO

	var forward := offset.normalized()
	var side := Vector2(-forward.y, forward.x)
	var weave := sin((Time.get_ticks_msec() / 1000.0) * frequency) * amplitude
	return (forward + side * weave).normalized() * speed
