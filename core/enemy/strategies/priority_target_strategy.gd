class_name PriorityTargetStrategy
extends TargetingStrategy
## Selects the closest valid target in the highest-priority TargetKind bucket.

@export var priority_order: Array[TargetableComponent.TargetKind] = [
	TargetableComponent.TargetKind.TURRET,
	TargetableComponent.TargetKind.MINI_CORE,
	TargetableComponent.TargetKind.CORE,
]


func select_target(candidates: Array[TargetableComponent], origin: Vector2) -> TargetableComponent:
	for kind: TargetableComponent.TargetKind in priority_order:
		var best: TargetableComponent = null
		var best_dist_sq := INF
		for candidate: TargetableComponent in candidates:
			if not candidate.is_targetable or candidate.target_kind != kind:
				continue
			var dist_sq := origin.distance_squared_to(candidate.global_position)
			if dist_sq < best_dist_sq:
				best_dist_sq = dist_sq
				best = candidate
		if best != null:
			return best
	return null
