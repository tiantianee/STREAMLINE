class_name DoTEffect
extends UpgradeEffect
## Applies a timed Damage-over-Time effect to the hit Hurtbox.

@export var effect_id: StringName = &"dot"
@export_range(0.0, 5.0, 0.05) var damage_percent: float = 0.20
@export var tick_interval: float = 0.5
@export var duration: float = 3.0


func on_hit(ctx: ShotContext, hurtbox: Hurtbox, _handler: UpgradeHandlerComponent, _state: Dictionary) -> void:
	if hurtbox == null or ctx.damage <= 0.0:
		return
	var tick_damage := maxi(1, int(roundf(ctx.base_damage * damage_percent)))
	hurtbox.apply_dot(effect_id, tick_damage, tick_interval, duration)
