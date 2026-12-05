class_name SellComponent extends Node
## Reusable sell behaviour for placed, mountable objects (turrets, shields, future terminals).
## Lives as a child of the object it sells; UpgradePanel drives it through the host's
## `sell_component` export. Emits SignalBus.object_sold with the refund and the upgrades
## the host returned before the host is dismantled.

## Group that WaveHandler joins so selling can read the current wave phase.
const WAVE_HANDLER_GROUP: StringName = &"wave_handler"

## Base refund paid when the host object is sold (equipped upgrades are not included here).
@export var base_value: float = 0.0
## When true, selling is blocked while a WaveHandler in the BATTLE state exists.
@export var require_wave_check: bool = true
## When true, the host's equipped upgrades are collected and returned through object_sold.
@export var return_upgrades: bool = true

## Guards against a double sale (button spam / repeated signals).
var _is_sold: bool = false


## Caller: UpgradePanel._refresh_sell() (value label) and sell().
## Mutates: nothing. Returns the refund the player would receive.
func get_sell_value() -> float:
	return maxf(base_value, 0.0)


## Caller: UpgradePanel._refresh_sell() (button tooltip) and can_sell().
## Mutates: nothing. Returns "" when selling is allowed, otherwise a player-facing reason.
func get_block_reason() -> String:
	if _is_sold:
		return "Already sold."
	var host := get_parent()
	if host == null or not is_instance_valid(host):
		return "Nothing to sell."
	if require_wave_check and is_inside_tree():
		var wave_handler := get_tree().get_first_node_in_group(WAVE_HANDLER_GROUP) as WaveHandler
		if wave_handler != null and wave_handler.state == WaveHandler.State.BATTLE:
			return "Cannot sell during battle."
	return ""


## Caller: UpgradePanel._refresh_sell().
## Mutates: nothing.
func can_sell() -> bool:
	return get_block_reason().is_empty()


## Caller: UpgradePanel._on_sell_pressed().
## Mutates: _is_sold; collects the host's upgrades; emits SignalBus.object_sold; frees the host.
## Returns true when the sale went through.
func sell() -> bool:
	if not can_sell():
		return false
	var host := get_parent()
	_is_sold = true

	var returned: Array = []
	if return_upgrades and host.has_method("take_all_upgrades"):
		returned = host.take_all_upgrades()

	# Emit before freeing so listeners still receive a valid host reference.
	SignalBus.object_sold.emit(host, get_sell_value(), returned)

	if host.has_method("dismantle"):
		host.dismantle()
	else:
		host.queue_free()
	return true
