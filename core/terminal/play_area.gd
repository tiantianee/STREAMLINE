class_name PlayArea extends Node
## Computes and caches the padded bounding rectangle of occupied cells in GridWorld.

const MARGIN: int = 4
const MAX_RANDOM_TRIES: int = 50

@export var grid_world: GridWorld:
	set(val):
		if grid_world == val:
			return
		_disconnect_grid_signals()
		grid_world = val
		_connect_grid_signals()
		_dirty = true

var _cached_rect: Rect2i = Rect2i()
var _dirty: bool = true


func _ready() -> void:
	if not grid_world:
		grid_world = get_tree().get_first_node_in_group("grid_world") as GridWorld
	else:
		_connect_grid_signals()
	if not SignalBus.grid_expanded.is_connected(_on_grid_expanded):
		SignalBus.grid_expanded.connect(_on_grid_expanded)


func _exit_tree() -> void:
	_disconnect_grid_signals()
	if SignalBus.grid_expanded.is_connected(_on_grid_expanded):
		SignalBus.grid_expanded.disconnect(_on_grid_expanded)


func get_rect() -> Rect2i:
	if not _dirty:
		return _cached_rect

	if not grid_world and is_inside_tree():
		grid_world = get_tree().get_first_node_in_group("grid_world") as GridWorld

	var pad := Vector2i(MARGIN, MARGIN)
	if grid_world and not grid_world._cells.is_empty():
		var first: bool = true
		var min_cell := Vector2i.ZERO
		var max_cell := Vector2i.ZERO
		for cell: Vector2i in grid_world._cells.keys():
			if first:
				min_cell = cell
				max_cell = cell
				first = false
			else:
				min_cell.x = mini(min_cell.x, cell.x)
				min_cell.y = mini(min_cell.y, cell.y)
				max_cell.x = maxi(max_cell.x, cell.x)
				max_cell.y = maxi(max_cell.y, cell.y)
		_cached_rect = Rect2i(min_cell - pad, (max_cell - min_cell) + Vector2i.ONE + pad * 2)
	else:
		# Fallback to main core footprint if grid is somehow empty
		var fallback_pos := Vector2i.ZERO
		var fallback_size := Vector2i.ONE
		if is_inside_tree():
			var main_core := get_tree().get_first_node_in_group("main_core")
			if main_core:
				var gb := main_core.get_node_or_null("GridBody") as GridBody
				if gb:
					fallback_pos = gb.grid_origin
					fallback_size = gb.grid_size
		_cached_rect = Rect2i(fallback_pos - pad, fallback_size + pad * 2)

	# TODO: Hook map expansion here when PlayArea exceeds GridWorld bounds.
	_dirty = false
	return _cached_rect


func random_edge_cell() -> Vector2i:
	var rect := get_rect()
	var left: int = rect.position.x
	var right: int = rect.end.x - 1
	var top: int = rect.position.y
	var bottom: int = rect.end.y - 1

	for _attempt in range(20):
		var side: int = randi_range(0, 3)
		var cell := Vector2i.ZERO
		match side:
			0:
				cell = Vector2i(randi_range(left, right), top)
			1:
				cell = Vector2i(right, randi_range(top, bottom))
			2:
				cell = Vector2i(randi_range(left, right), bottom)
			3:
				cell = Vector2i(left, randi_range(top, bottom))
		if not grid_world or not grid_world.is_cell_occupied(cell):
			return cell

	# Deterministic fallback scan around border
	for x in range(left, right + 1):
		for y in [top, bottom]:
			var cell := Vector2i(x, y)
			if not grid_world or not grid_world.is_cell_occupied(cell):
				return cell
	for y in range(top + 1, bottom):
		for x in [left, right]:
			var cell := Vector2i(x, y)
			if not grid_world or not grid_world.is_cell_occupied(cell):
				return cell
	return Vector2i(left, top)


func random_free_cell(size: Vector2i = Vector2i.ONE) -> Vector2i:
	if not grid_world:
		return Vector2i(-1, -1)

	var rect := get_rect()
	var min_x: int = rect.position.x
	var max_x: int = rect.end.x - size.x
	var min_y: int = rect.position.y
	var max_y: int = rect.end.y - size.y
	if max_x < min_x or max_y < min_y:
		return Vector2i(-1, -1)

	for _i in range(MAX_RANDOM_TRIES):
		var candidate := Vector2i(randi_range(min_x, max_x), randi_range(min_y, max_y))
		if grid_world.can_occupy_area(candidate, size):
			return candidate

	for y in range(min_y, max_y + 1):
		for x in range(min_x, max_x + 1):
			var candidate := Vector2i(x, y)
			if grid_world.can_occupy_area(candidate, size):
				return candidate

	return Vector2i(-1, -1)


func _connect_grid_signals() -> void:
	if not grid_world:
		return
	if not grid_world.cell_occupied.is_connected(_on_grid_changed):
		grid_world.cell_occupied.connect(_on_grid_changed)
	if not grid_world.cell_freed.is_connected(_on_grid_changed):
		grid_world.cell_freed.connect(_on_grid_changed)


func _disconnect_grid_signals() -> void:
	if not grid_world:
		return
	if grid_world.cell_occupied.is_connected(_on_grid_changed):
		grid_world.cell_occupied.disconnect(_on_grid_changed)
	if grid_world.cell_freed.is_connected(_on_grid_changed):
		grid_world.cell_freed.disconnect(_on_grid_changed)


func _on_grid_changed(_cell: Vector2i, _body: GridBody) -> void:
	_dirty = true


# Callers: SignalBus.grid_expanded (_global/signal_bus.gd).
# Behavior & Mutations: Invalidates cached PlayArea rect after GridWorld expands and shifts cell indices.
func _on_grid_expanded(_new_size: Vector2i) -> void:
	_dirty = true
