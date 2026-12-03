class_name NearestTargetStrategy
extends TargetingStrategy
## Selects the closest targetable candidate whose TargetKind is allowed.

@export var allowed_kinds: Array[TargetableComponent.TargetKind] = [
	TargetableComponent.TargetKind.CORE,
	TargetableComponent.TargetKind.MINI_CORE,
	TargetableComponent.TargetKind.TURRET,
]


func select_target(candidates: Array[TargetableComponent], origin: Vector2) -> TargetableComponent:
	var best: TargetableComponent = null
	var best_dist_sq := INF

	for candidate: TargetableComponent in candidates:
		if not candidate.is_targetable:
			continue
		if not allowed_kinds.has(candidate.target_kind):
			continue
		var dist_sq := origin.distance_squared_to(candidate.global_position)
		if dist_sq < best_dist_sq:
			best_dist_sq = dist_sq
			best = candidate

	return best
