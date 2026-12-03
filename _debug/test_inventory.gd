extends Node2D
## Debug scene driver that places the main Core on GridWorld so inventory placement can be tested immediately.

@onready var grid_world: GridWorld = get_node_or_null("%GridWorld")
@onready var core: Core = get_node_or_null("%Core")


# Callers: Godot Engine (on node ready).
# Behavior & Mutations: Places the Core in the center of GridWorld so sockets, power, and adjacency can be tested.
func _ready() -> void:
	if not grid_world or not core or not core.grid_body:
		return
	var start_cell := Vector2i(
		(grid_world.cell_x_amount - core.grid_body.cell_x_amount) / 2,
		(grid_world.cell_y_amount - core.grid_body.cell_y_amount) / 2
	)
	if core.grid_body.occupy_at(start_cell):
		core.global_position = grid_world.grid_to_world_center(
			start_cell,
			core.grid_body.cell_x_amount,
			core.grid_body.cell_y_amount
		)
