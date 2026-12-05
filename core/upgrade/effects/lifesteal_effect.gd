class_name LifestealEffect
extends UpgradeEffect
## Heals the turret for a percentage of damage dealt on hit (or on crit only).

@export_range(0.0, 1.0, 0.01) var heal_percent: float = 0.05
@export var crit_only: bool = false


func on_hit(ctx: ShotContext, _hurtbox: Hurtbox, handler: UpgradeHandlerComponent, _state: Dictionary) -> void:
	if ctx.damage <= 0.0:
		return
	if crit_only and not ctx.is_crit:
		return
	handler.request_heal(ctx.damage * heal_percent)
