class_name TargetRampEffect
extends UpgradeEffect
## Stacks a damage multiplier when consecutively shooting the same target within `reset_window` seconds.

@export var multiplier_per_stack: float = 1.05
@export var max_stacks: int = 3
@export var reset_window: float = 1.0


func on_before_fire(ctx: ShotContext, state: Dictionary) -> void:
	var now: float = Time.get_ticks_msec() / 1000.0
	var last_target: int = state.get("target_id", 0)
	var last_time: float = state.get("last_time", -999.0)
	var stacks: int = state.get("stacks", 0)

	if ctx.target_id != 0 and ctx.target_id == last_target and (now - last_time) <= reset_window:
		stacks = mini(stacks + 1, max_stacks)
	else:
		stacks = 0

	state["target_id"] = ctx.target_id
	state["last_time"] = now
	state["stacks"] = stacks

	if stacks > 0:
		ctx.damage *= pow(multiplier_per_stack, stacks)
