class_name ShieldEffect
extends Resource
## Base Strategy Resource for reusable ShieldPlugin upgrade gimmicks.
## Store any per-shield runtime state inside the provided `state` Dictionary.


func on_process(_delta: float, _handler: ShieldUpgradeHandlerComponent, _state: Dictionary) -> void:
	pass


## Returns the resulting shield HP after absorbing `incoming_damage`.
func on_shield_absorb(incoming_damage: float, current_shield: float, _state: Dictionary) -> float:
	return maxf(current_shield - incoming_damage, 0.0)


func on_owner_damaged(_state: Dictionary) -> void:
	pass
