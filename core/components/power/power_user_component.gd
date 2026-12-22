class_name PowerUserComponent
extends PowerComponent
## Grants an entity the ability to consume electrical power (a load to ground).
## Resistance may be zero-ish for a short, or huge for an idle terminal.

const MIN_RESISTANCE: float = 0.01

@export var resistance: float = 10.0
@export var min_voltage: float = 0.1

var delivered_voltage: float = 0.0
var delivered_current: float = 0.0
var delivered_power: float = 0.0
var is_powered: bool = false


# Callers: Godot Engine (on node ready).
# Behavior & Mutations: Registers in the "power_user" group and caches the GridBody.
func _ready() -> void:
	add_to_group("power_user")
	super._ready()


# Callers: PowerNetwork.recompute (core/terminal/PowerNetwork.gd).
# Behavior & Mutations: Writes V/I/P for this load and emits SignalBus.power_user_changed when the powered state flips.
func apply_voltage(value: float) -> void:
	var v := maxf(value, 0.0)
	var r := maxf(resistance, MIN_RESISTANCE)
	delivered_voltage = v
	delivered_current = v / r
	delivered_power = v * delivered_current
	var next_powered: bool = v >= min_voltage
	if next_powered == is_powered:
		return
	is_powered = next_powered
	SignalBus.power_user_changed.emit(self, is_powered, delivered_voltage, delivered_current, delivered_power)


# Callers: TooltipComponent power readout (core/components/tooltip_component.gd).
# Behavior & Mutations: Returns formatted live stats; no mutations.
func get_readout() -> Dictionary:
	return {
		"Voltage": "%.1f V" % delivered_voltage,
		"Current": "%.2f A" % delivered_current,
		"Resistance": "%.1f \u03a9" % maxf(resistance, MIN_RESISTANCE),
	}
