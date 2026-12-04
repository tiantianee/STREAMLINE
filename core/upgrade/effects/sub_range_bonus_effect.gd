class_name SubRangeBonusEffect
extends UpgradeEffect
## Multiplies damage when the target is within (or outside) `sub_range` distance.

@export var sub_range: float = 20.0
@export var damage_multiplier: float = 1.15
@export var trigger_inside: bool = true


func on_before_fire(ctx: ShotContext, _state: Dictionary) -> void:
	var matches := ctx.distance_to_target <= sub_range if trigger_inside else ctx.distance_to_target >= sub_range
	if matches:
		ctx.damage *= damage_multiplier
