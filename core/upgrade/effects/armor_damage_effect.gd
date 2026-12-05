class_name ArmorDamageEffect
extends UpgradeEffect
## Multiplies shot damage against armored targets (e.g. 1.5 for AP Round, 0.0 for HP Round).

@export var armored_multiplier: float = 1.5


func on_before_fire(ctx: ShotContext, _state: Dictionary) -> void:
	if ctx.target_is_armored:
		ctx.damage *= armored_multiplier
