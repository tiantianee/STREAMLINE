class_name EnergyComponent extends Node
## Holds an entity's electrical current state and calculates power consumption/pass-through.
## Does NOT reference the grid directly; PowerNetwork writes charges into this component.

signal charge_changed(strength: int)

@export var source_strength: int = 0
## Whether this entity conducts electricity (e.g. closed lever = true, open lever = false).
@export var conducts: bool = true
## Power consumed/dropped by this entity (e.g. number of active plugins).
@export var drop: int = 0

## Current electrical charge received from the network (written by PowerNetwork only).
var charge: int = 0


func _ready() -> void:
	add_to_group("energy")


func _exit_tree() -> void:
	remove_from_group("energy")


## Returns true if this entity generates power (e.g. Core or Generator).
func is_source() -> bool:
	return source_strength > 0


## Returns the output power passed to neighbors based on current charge.
func get_output() -> int:
	if not conducts:
		return 0
	return maxi(charge - drop, 0)


## Returns what the output power would be from an arbitrary incoming strength.
func get_output_from(incoming: int) -> int:
	if not conducts:
		return 0
	return maxi(incoming - drop, 0)


## Updates the charge received and emits charge_changed if the value changed.
func set_charge(v: int) -> void:
	if v == charge:
		return
	charge = v
	charge_changed.emit(charge)
