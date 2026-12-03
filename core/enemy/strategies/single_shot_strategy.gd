class_name SingleShotStrategy
extends FirePatternStrategy
## Fires a single projectile directly toward the target position.


func compute_directions(origin: Vector2, target_pos: Vector2) -> Array[Vector2]:
	var dir := (target_pos - origin).normalized()
	if dir == Vector2.ZERO:
		dir = Vector2.RIGHT
	return [dir]
