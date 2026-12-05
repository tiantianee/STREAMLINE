class_name ShieldRegenAuraEffect
extends ShieldEffect
## Regenerates HP/s for covered units inside the shield's aura (and optionally self).

@export var regen_per_sec: float = 2.0
@export var include_self: bool = false


func on_process(delta: float, handler: ShieldUpgradeHandlerComponent, _state: Dictionary) -> void:
	var amount := regen_per_sec * delta
	if amount <= 0.0:
		return
	handler.request_ally_heal(amount)
	if include_self:
		handler.request_self_heal(amount)
