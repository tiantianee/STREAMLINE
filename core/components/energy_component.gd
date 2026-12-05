class_name EnergyComponent extends Node
## Holds an entity's electrical current state and calculates power consumption/pass-through.
## Does NOT reference the grid directly; PowerNetwork writes charges into this component.

signal charge_changed(strength: int)

const DIR_UP: int = 1
const DIR_RIGHT: int = 2
const DIR_DOWN: int = 4
const DIR_LEFT: int = 8
const DIR_ALL: int = 15

@export var source_strength: int = 0
## Whether this entity conducts electricity (e.g. closed lever = true, open lever = false).
@export var conducts: bool = true
## Power consumed/dropped by this entity (e.g. number of active plugins).
@export var drop: int = 0
## Cardinal directions this entity can send/receive power through (all 4 sides by default).
@export_flags("Up:1", "Right:2", "Down:4", "Left:8") var connection_mask: int = DIR_ALL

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


# Callers: Wire._update_connections, EnergyComponent.can_connect_dir (core/components/energy_component.gd).
# Behavior & Mutations: Converts a cardinal Vector2i direction to its connection_mask bit; no state mutations.
static func dir_to_bit(dir: Vector2i) -> int:
	if dir == Vector2i.UP:
		return DIR_UP
	if dir == Vector2i.RIGHT:
		return DIR_RIGHT
	if dir == Vector2i.DOWN:
		return DIR_DOWN
	if dir == Vector2i.LEFT:
		return DIR_LEFT
	return 0


# Callers: PowerNetwork.get_neighbors_of (core/terminal/PowerNetwork.gd), Wire._update_connections (core/terminal/wire.gd).
# Behavior & Mutations: Returns true if this EnergyComponent permits conduction along dir; no state mutations.
func can_connect_dir(dir: Vector2i) -> bool:
	var bit := dir_to_bit(dir)
	return bit != 0 and (connection_mask & bit) != 0
