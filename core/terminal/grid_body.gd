class_name GridBody extends Node
## Component defining the grid footprint of an entity and setting which cells are occupied.

signal placed_in_grid(origin: Vector2i)
signal moved_in_grid(from_origin: Vector2i, to_origin: Vector2i)
signal removed_from_grid(origin: Vector2i)

@export_group("Grid Footprint")
@export var cell_size: int = 32
@export var cell_x_amount: int = 1
@export var cell_y_amount: int = 1
@export var grid_origin: Vector2i = Vector2i.ZERO

@export_group("World Connection")
@export var grid_world: GridWorld:
	set(val):
		grid_world = val
		sync_with_grid_world()

## True while cells are reserved in a GridWorld.
var placed: bool = false

# Compatibility alias with Vector2i grid_size
var grid_size: Vector2i:
	get:
		return Vector2i(cell_x_amount, cell_y_amount)
	set(val):
		cell_x_amount = val.x
		cell_y_amount = val.y


func _ready() -> void:
	_resolve_grid_world()


func _exit_tree() -> void:
	release()


func _resolve_grid_world() -> void:
	if not grid_world and is_inside_tree():
		grid_world = get_tree().get_first_node_in_group("grid_world") as GridWorld
	sync_with_grid_world()


## Syncs cell size with the assigned or discovered GridWorld.
func sync_with_grid_world() -> void:
	if grid_world:
		cell_size = grid_world.cell_size


## Sets which cells are occupied in GridWorld at the given origin.
func occupy_at(origin: Vector2i) -> bool:
	_resolve_grid_world()
	if not grid_world:
		return false
	if grid_world.occupy(self, origin):
		var old_origin := grid_origin
		var was_placed := placed
		grid_origin = origin
		placed = true
		if was_placed:
			moved_in_grid.emit(old_origin, origin)
		else:
			placed_in_grid.emit(origin)
		return true
	return false


## Releases occupied cells from GridWorld.
func release() -> void:
	if grid_world and placed:
		var old_origin := grid_origin
		grid_world.release(self)
		placed = false
		removed_from_grid.emit(old_origin)


## Returns all cell coordinates this body currently occupies.
func get_occupied_cells() -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	for y in range(cell_y_amount):
		for x in range(cell_x_amount):
			cells.append(grid_origin + Vector2i(x, y))
	return cells
