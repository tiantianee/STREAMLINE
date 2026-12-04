class_name DeflectChanceEffect
extends UpgradeEffect
## Grants a chance to deflect (negate) an incoming enemy projectile.

@export_range(0.0, 1.0, 0.01) var deflect_chance: float = 0.30


func on_incoming_hit(_damage: int, _state: Dictionary) -> bool:
	return randf() < deflect_chance
