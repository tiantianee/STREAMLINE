class_name PeriodicShotEffect
extends UpgradeEffect
## After shooting `shots_required` bullets, the next shot deals multiplied damage.

@export var shots_required: int = 5
@export var damage_multiplier: float = 1.5


func on_before_fire(ctx: ShotContext, state: Dictionary) -> void:
	var count: int = state.get("count", 0)
	if count >= shots_required:
		state["count"] = 0
		ctx.damage *= damage_multiplier
	else:
		state["count"] = count + 1
