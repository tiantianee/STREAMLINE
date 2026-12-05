class_name ShieldFloorEffect
extends ShieldEffect
## Prevents shield HP from dropping below `min_shield_hp` for `duration` seconds on a `cooldown`.

@export var min_shield_hp: float = 15.0
@export var duration: float = 10.0
@export var cooldown: float = 60.0


func on_process(delta: float, _handler: ShieldUpgradeHandlerComponent, state: Dictionary) -> void:
	var active_rem: float = float(state.get("active_rem", 0.0))
	if active_rem > 0.0:
		active_rem -= delta
		state["active_rem"] = maxf(active_rem, 0.0)
		if active_rem <= 0.0:
			state["cd_rem"] = cooldown
		return

	var cd_rem: float = float(state.get("cd_rem", 0.0))
	if cd_rem > 0.0:
		state["cd_rem"] = maxf(cd_rem - delta, 0.0)


func on_shield_absorb(incoming_damage: float, current_shield: float, state: Dictionary) -> float:
	var projected := maxf(current_shield - incoming_damage, 0.0)
	var active_rem: float = float(state.get("active_rem", 0.0))
	if active_rem > 0.0:
		return maxf(projected, min_shield_hp)

	var cd_rem: float = float(state.get("cd_rem", 0.0))
	if projected < min_shield_hp and cd_rem <= 0.0 and current_shield >= min_shield_hp:
		state["active_rem"] = duration
		return min_shield_hp

	return projected
