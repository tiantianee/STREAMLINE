class_name GridWorld extends Node2D
## Sets the grid on the main scene and tracks occupied and unoccupied cells.

signal cell_occupied(cell: Vector2i, body: GridBody)
signal cell_freed(cell: Vector2i, body: GridBody)

@export_group("Grid Settings")
@export var cell_size: int = 32:
	set(val):
		cell_size = val
		queue_redraw()

@export var cell_x_amount: int = 10:
	set(val):
		cell_x_amount = val
		queue_redraw()

@export var cell_y_amount: int = 10:
	set(val):
		cell_y_amount = val
		queue_redraw()

@export_group("Centering & Placement")
## If true, centers the grid layout symmetrically around this node's position.
@export var centered: bool = true:
	set(val):
		centered = val
		queue_redraw()

## If true, automatically positions this node at the center of the viewport at runtime.
@export var center_on_viewport: bool = true:
	set(val):
		center_on_viewport = val
		if is_inside_tree() and center_on_viewport:
			_center_in_viewport()

## Optional local offset applied to the grid origin.
@export var grid_offset: Vector2 = Vector2.ZERO:
	set(val):
		grid_offset = val
		queue_redraw()

@export_group("Debug Drawing")
@export var debug_draw_grid: bool = true:
	set(val):
		debug_draw_grid = val
		queue_redraw()

## Maps Vector2i cell -> GridBody occupying it.
var _cells: Dictionary = {}


func _enter_tree() -> void:
	add_to_group("grid_world")


func _ready() -> void:
	add_to_group("grid_world")
	if center_on_viewport:
		_center_in_viewport()
		var vp := get_viewport()
		if vp and not vp.size_changed.is_connected(_center_in_viewport):
			vp.size_changed.connect(_center_in_viewport)


func _center_in_viewport() -> void:
	var vp := get_viewport()
	if vp:
		global_position = vp.get_visible_rect().size * 0.5
		queue_redraw()


# ---------------------------------------------------------------------------
# Bounds and Occupancy Checks
# ---------------------------------------------------------------------------

func is_cell_in_bounds(cell: Vector2i) -> bool:
	return cell.x >= 0 and cell.x < cell_x_amount and cell.y >= 0 and cell.y < cell_y_amount


func is_cell_occupied(cell: Vector2i, ignore_body: GridBody = null) -> bool:
	if not _cells.has(cell):
		return false
	if ignore_body != null and _cells[cell] == ignore_body:
		return false
	return true


func can_occupy(body: GridBody, origin: Vector2i) -> bool:
	return can_occupy_area(origin, body.grid_size, body)


func can_occupy_area(origin: Vector2i, size: Vector2i, ignore_body: GridBody = null) -> bool:
	for y in range(size.y):
		for x in range(size.x):
			var cell := origin + Vector2i(x, y)
			if not is_cell_in_bounds(cell) or is_cell_occupied(cell, ignore_body):
				return false
	return true


# ---------------------------------------------------------------------------
# Occupancy Mutations
# ---------------------------------------------------------------------------

func occupy(body: GridBody, origin: Vector2i) -> bool:
	if not can_occupy(body, origin):
		return false
	# Free any cells previously held by this body
	release(body)
	for y in range(body.cell_y_amount):
		for x in range(body.cell_x_amount):
			var cell := origin + Vector2i(x, y)
			_cells[cell] = body
			cell_occupied.emit(cell, body)
	queue_redraw()
	return true


func release(body: GridBody) -> void:
	var to_remove: Array[Vector2i] = []
	for cell: Vector2i in _cells:
		if _cells[cell] == body:
			to_remove.append(cell)
	for cell in to_remove:
		_cells.erase(cell)
		cell_freed.emit(cell, body)
	if not to_remove.is_empty():
		queue_redraw()


func get_body_at(cell: Vector2i) -> GridBody:
	return _cells.get(cell, null)


# ---------------------------------------------------------------------------
# Coordinate Conversion & Offsets
# ---------------------------------------------------------------------------

## Returns the local-space top-left corner of cell (0, 0).
func get_grid_origin_local() -> Vector2:
	var base := Vector2.ZERO
	if centered:
		base = -Vector2(cell_x_amount * cell_size, cell_y_amount * cell_size) * 0.5
	return base + grid_offset


func world_to_grid(world_pos: Vector2) -> Vector2i:
	var cs := maxf(float(cell_size), 1.0)
	var local := to_local(world_pos) - get_grid_origin_local()
	return Vector2i(floori(local.x / cs), floori(local.y / cs))


func grid_to_world_top_left(cell: Vector2i) -> Vector2:
	return to_global(get_grid_origin_local() + Vector2(cell * cell_size))


func grid_to_world_center(cell: Vector2i, width: int = 1, height: int = 1) -> Vector2:
	return grid_to_world_top_left(cell) + Vector2(width * cell_size, height * cell_size) * 0.5


# ---------------------------------------------------------------------------
# Simple Debug Grid Drawing
# ---------------------------------------------------------------------------

func _draw() -> void:
	if not debug_draw_grid:
		return

	var origin := get_grid_origin_local()
	var total_w := float(cell_x_amount * cell_size)
	var total_h := float(cell_y_amount * cell_size)
	var line_color := Color(0.4, 0.5, 0.6, 0.35)
	var border_color := Color(0.4, 0.6, 0.9, 0.7)
	var occupied_color := Color(0.9, 0.2, 0.2, 0.3)

	# Grid lines
	for x in range(cell_x_amount + 1):
		var p1 := origin + Vector2(x * cell_size, 0)
		var p2 := origin + Vector2(x * cell_size, total_h)
		draw_line(p1, p2, line_color)
	for y in range(cell_y_amount + 1):
		var p1 := origin + Vector2(0, y * cell_size)
		var p2 := origin + Vector2(total_w, y * cell_size)
		draw_line(p1, p2, line_color)

	# Outer border
	draw_rect(Rect2(origin, Vector2(total_w, total_h)), border_color, false, 2.0)

	# Occupied cells
	for cell: Vector2i in _cells.keys():
		draw_rect(Rect2(origin + Vector2(cell * cell_size), Vector2(cell_size, cell_size)), occupied_color, true)
