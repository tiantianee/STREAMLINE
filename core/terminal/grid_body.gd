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
## If true, entities freely placed in a scene automatically snap and occupy their nearest GridWorld cell on ready.
@export var snap_on_ready: bool = true

## True while cells are reserved in a GridWorld.
var placed: bool = false

# Compatibility alias with Vector2i grid_size
var grid_size: Vector2i:
	get:
		return Vector2i(cell_x_amount, cell_y_amount)
	set(val):
		cell_x_amount = val.x
		cell_y_amount = val.y


# Callers: Godot Engine (on node ready).
# Behavior & Mutations: Resolves GridWorld and schedules deferred auto-snap for editor-placed entities.
func _ready() -> void:
	_resolve_grid_world()
	if snap_on_ready:
		call_deferred("_auto_snap_to_grid")


# Callers: GridBody._ready (deferred, core/terminal/grid_body.gd).
# Behavior & Mutations: Snaps an unplaced Node2D parent to the nearest GridWorld cell and occupies it if valid.
func _auto_snap_to_grid() -> void:
	if not snap_on_ready or placed or not is_inside_tree():
		return
	_resolve_grid_world()
	if not grid_world:
		return
	var parent_2d := get_parent() as Node2D
	if not parent_2d:
		return

	var drag := _find_draggable_body(parent_2d)
	if drag and (drag.is_dragging() or not drag.occupy_grid_on_drop):
		return

	var cs := float(grid_world.cell_size)
	var top_left := parent_2d.global_position - Vector2(cell_x_amount, cell_y_amount) * cs * 0.5
	var target_cell := grid_world.world_to_grid(top_left + Vector2(cs, cs) * 0.5)
	if occupy_at(target_cell):
		parent_2d.global_position = grid_world.grid_to_world_center(target_cell, cell_x_amount, cell_y_amount)


# Callers: GridBody._auto_snap_to_grid (core/terminal/grid_body.gd).
# Behavior & Mutations: Finds a sibling DraggableBody on parent_node if present; no state mutations.
func _find_draggable_body(parent_node: Node) -> DraggableBody:
	var direct := parent_node.get_node_or_null("DraggableBody") as DraggableBody
	if direct:
		return direct
	for child in parent_node.get_children():
		if child is DraggableBody:
			return child as DraggableBody
	return null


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
