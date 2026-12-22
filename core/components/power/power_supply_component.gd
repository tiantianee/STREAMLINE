class_name PowerSupplyComponent
extends PowerComponent
## Grants an entity the ability to supply voltage to the power network.

@export var voltage: float = 12.0

## Total current demanded by the island this supply feeds (written by PowerNetwork).
var delivered_current: float = 0.0


# Callers: Godot Engine (on node ready).
# Behavior & Mutations: Registers in the "power_supply" group and caches the GridBody.
func _ready() -> void:
	add_to_group("power_supply")
	super._ready()


# Callers: Core.setup, external setup.
# Behavior & Mutations: Sets a non-negative voltage and emits SignalBus.power_supply_voltage_changed on change.
func set_voltage(value: float) -> void:
	var next := maxf(value, 0.0)
	if is_equal_approx(voltage, next):
		return
	voltage = next
	SignalBus.power_supply_voltage_changed.emit(self, voltage)


# Callers: PowerNetwork.recompute (core/terminal/PowerNetwork.gd).
# Behavior & Mutations: Stores the island's total current for readouts; no signals.
func set_delivered_current(value: float) -> void:
	delivered_current = maxf(value, 0.0)
