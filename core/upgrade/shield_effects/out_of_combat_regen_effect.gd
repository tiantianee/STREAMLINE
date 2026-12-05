class_name OutOfCombatRegenEffect
extends ShieldEffect
## Regenerates the ShieldPlugin's own HP when it has not been attacked for `delay_seconds`.

@export var regen_per_sec: float = 5.0
@export var delay_seconds: float = 5.0


func on_owner_damaged(state: Dictionary) -> void:
	state["idle_time"] = 0.0


func on_process(delta: float, handler: ShieldUpgradeHandlerComponent, state: Dictionary) -> void:
	var idle: float = float(state.get("idle_time", delay_seconds)) + delta
	state["idle_time"] = idle
	if idle >= delay_seconds:
		handler.request_self_heal(regen_per_sec * delta)
