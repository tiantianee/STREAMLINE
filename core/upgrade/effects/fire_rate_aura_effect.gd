class_name FireRateAuraEffect
extends UpgradeEffect
## Slows the fire rate of enemy TargetableComponents while they remain inside turret range.

@export_range(0.0, 0.9, 0.01) var slow_percent: float = 0.15


func on_enemy_entered_range(target: TargetableComponent, source_id: int, _state: Dictionary) -> void:
	var interval_mult := 1.0 / maxf(1.0 - slow_percent, 0.1)
	target.set_fire_rate_modifier(source_id, interval_mult)


func on_enemy_exited_range(target: TargetableComponent, source_id: int, _state: Dictionary) -> void:
	target.clear_fire_rate_modifier(source_id)
