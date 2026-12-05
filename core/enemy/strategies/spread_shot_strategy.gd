class_name SpreadShotStrategy
extends FirePatternStrategy
## Fires `shot_count` projectiles evenly spaced across `spread_angle_deg`.

@export var shot_count: int = 3
@export var spread_angle_deg: float = 28.0


func compute_directions(origin: Vector2, target_pos: Vector2) -> Array[Vector2]:
	var base_dir := (target_pos - origin).normalized()
	if base_dir == Vector2.ZERO:
		base_dir = Vector2.RIGHT
	if shot_count <= 1:
		return [base_dir]

	var results: Array[Vector2] = []
	var total_rad := deg_to_rad(spread_angle_deg)
	var step := total_rad / float(shot_count - 1)
	var start := -total_rad * 0.5
	for i in range(shot_count):
		results.append(base_dir.rotated(start + step * float(i)))
	return results
