class_name Socket extends Node2D
## Represents one socket cell inside a Terminal.
## Plugins are attached here at runtime; never pre-placed in the scene.

signal plugin_changed(new_plugin: Node)
signal power_changed(is_powered: bool)

var cell: Vector2i = Vector2i.ZERO
var plugin: Node = null
var powered: bool = false
## Solved voltage of the terminal this socket belongs to (for readouts).
var voltage: float = 0.0

func _ready() -> void:
	add_to_group("sockets")

func is_empty() -> bool:
	return plugin == null

func set_plugin(new_plugin: Node) -> void:
	plugin = new_plugin
	plugin_changed.emit(plugin)

func set_powered(value: bool) -> void:
	if powered == value:
		return
	powered = value
	power_changed.emit(powered)

func set_voltage(value: float) -> void:
	voltage = maxf(value, 0.0)

func get_world_cell(grid_world: GridWorld) -> Vector2i:
	return grid_world.world_to_grid(global_position)
