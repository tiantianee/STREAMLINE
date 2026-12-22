class_name Wire extends Node2D
## Smart-facing power wire that defaults to horizontal (Left/Right) when isolated,
## auto-faces/forks toward adjacent Wires and power components, and updates its sprite frame & rotation.

const SHAPE_TABLE: Dictionary = {
	0: {"mask": PowerPassingComponent.DIR_LEFT | PowerPassingComponent.DIR_RIGHT, "frame": 0, "deg": 90.0},
	PowerPassingComponent.DIR_UP: {"mask": PowerPassingComponent.DIR_UP | PowerPassingComponent.DIR_DOWN, "frame": 0, "deg": 0.0},
	PowerPassingComponent.DIR_DOWN: {"mask": PowerPassingComponent.DIR_UP | PowerPassingComponent.DIR_DOWN, "frame": 0, "deg": 0.0},
	PowerPassingComponent.DIR_UP | PowerPassingComponent.DIR_DOWN: {"mask": PowerPassingComponent.DIR_UP | PowerPassingComponent.DIR_DOWN, "frame": 0, "deg": 0.0},
	PowerPassingComponent.DIR_LEFT: {"mask": PowerPassingComponent.DIR_LEFT | PowerPassingComponent.DIR_RIGHT, "frame": 0, "deg": 90.0},
	PowerPassingComponent.DIR_RIGHT: {"mask": PowerPassingComponent.DIR_LEFT | PowerPassingComponent.DIR_RIGHT, "frame": 0, "deg": 90.0},
	PowerPassingComponent.DIR_LEFT | PowerPassingComponent.DIR_RIGHT: {"mask": PowerPassingComponent.DIR_LEFT | PowerPassingComponent.DIR_RIGHT, "frame": 0, "deg": 90.0},
	PowerPassingComponent.DIR_UP | PowerPassingComponent.DIR_RIGHT: {"mask": PowerPassingComponent.DIR_UP | PowerPassingComponent.DIR_RIGHT, "frame": 1, "deg": 0.0},
	PowerPassingComponent.DIR_RIGHT | PowerPassingComponent.DIR_DOWN: {"mask": PowerPassingComponent.DIR_RIGHT | PowerPassingComponent.DIR_DOWN, "frame": 1, "deg": 90.0},
	PowerPassingComponent.DIR_DOWN | PowerPassingComponent.DIR_LEFT: {"mask": PowerPassingComponent.DIR_DOWN | PowerPassingComponent.DIR_LEFT, "frame": 1, "deg": 180.0},
	PowerPassingComponent.DIR_LEFT | PowerPassingComponent.DIR_UP: {"mask": PowerPassingComponent.DIR_LEFT | PowerPassingComponent.DIR_UP, "frame": 1, "deg": 270.0},
	PowerPassingComponent.DIR_UP | PowerPassingComponent.DIR_RIGHT | PowerPassingComponent.DIR_LEFT: {"mask": PowerPassingComponent.DIR_UP | PowerPassingComponent.DIR_RIGHT | PowerPassingComponent.DIR_LEFT, "frame": 3, "deg": 0.0},
	PowerPassingComponent.DIR_UP | PowerPassingComponent.DIR_RIGHT | PowerPassingComponent.DIR_DOWN: {"mask": PowerPassingComponent.DIR_UP | PowerPassingComponent.DIR_RIGHT | PowerPassingComponent.DIR_DOWN, "frame": 3, "deg": 90.0},
	PowerPassingComponent.DIR_RIGHT | PowerPassingComponent.DIR_DOWN | PowerPassingComponent.DIR_LEFT: {"mask": PowerPassingComponent.DIR_RIGHT | PowerPassingComponent.DIR_DOWN | PowerPassingComponent.DIR_LEFT, "frame": 3, "deg": 180.0},
	PowerPassingComponent.DIR_DOWN | PowerPassingComponent.DIR_LEFT | PowerPassingComponent.DIR_UP: {"mask": PowerPassingComponent.DIR_DOWN | PowerPassingComponent.DIR_LEFT | PowerPassingComponent.DIR_UP, "frame": 3, "deg": 270.0},
	PowerPassingComponent.DIR_ALL: {"mask": PowerPassingComponent.DIR_ALL, "frame": 2, "deg": 0.0},
}

@onready var sprite: Sprite2D = get_node_or_null("Sprite2D") as Sprite2D
@onready var grid_body: GridBody = get_node_or_null("GridBody") as GridBody
@onready var passing: PowerPassingComponent = get_node_or_null("PowerPassingComponent") as PowerPassingComponent
@onready var tooltip: TooltipComponent = get_node_or_null("TooltipComponent") as TooltipComponent

var _grid_world: GridWorld = null


# Callers: Godot Engine (on node ready).
# Behavior & Mutations: Connects PowerPassingComponent, GridBody, and GridWorld signals, and applies initial horizontal wire state.
func _ready() -> void:
	if passing:
		passing.connection_mask = PowerPassingComponent.DIR_LEFT | PowerPassingComponent.DIR_RIGHT

	if grid_body:
		grid_body.placed_in_grid.connect(_on_body_grid_event)
		grid_body.moved_in_grid.connect(_on_body_moved)
		grid_body.removed_from_grid.connect(_on_body_grid_event)

	_resolve_world_refs()
	_update_connections()
	if not SignalBus.grid_connection_changed.is_connected(_on_grid_connection_changed):
		SignalBus.grid_connection_changed.connect(_on_grid_connection_changed)


# Callers: Godot Engine (when node exits scene tree).
# Behavior & Mutations: Disconnects GridWorld and SignalBus listeners.
func _exit_tree() -> void:
	_disconnect_world_refs()
	if SignalBus.grid_connection_changed.is_connected(_on_grid_connection_changed):
		SignalBus.grid_connection_changed.disconnect(_on_grid_connection_changed)


# Callers: GridBody.placed_in_grid, GridBody.removed_from_grid (core/terminal/grid_body.gd).
# Behavior & Mutations: Re-resolves GridWorld and updates sprite frame, rotation, and connection_mask.
func _on_body_grid_event(_origin: Vector2i) -> void:
	_resolve_world_refs()
	_update_connections()


# Callers: GridBody.moved_in_grid (core/terminal/grid_body.gd).
# Behavior & Mutations: Re-resolves GridWorld and updates sprite frame, rotation, and connection_mask.
func _on_body_moved(_from_origin: Vector2i, _to_origin: Vector2i) -> void:
	_resolve_world_refs()
	_update_connections()


# Callers: GridWorld.cell_occupied, GridWorld.cell_freed (core/terminal/grid_world.gd).
# Behavior & Mutations: Updates this wire's facing/frame if a cell on or adjacent to grid_origin changed.
func _on_grid_changed(cell: Vector2i, _body: GridBody) -> void:
	if not grid_body or not grid_body.placed:
		return
	var diff := (cell - grid_body.grid_origin).abs()
	if diff.x + diff.y <= 1:
		_update_connections()


# Callers: SignalBus.grid_connection_changed (_global/signal_bus.gd), emitted when an adjacent Lever rotates its connection_mask.
# Behavior & Mutations: Refreshes this wire's connections if the changed cell is adjacent to grid_origin.
func _on_grid_connection_changed(cell: Vector2i) -> void:
	if not grid_body or not grid_body.placed:
		return
	var diff := (cell - grid_body.grid_origin).abs()
	if diff.x + diff.y == 1:
		_update_connections()


# Callers: Wire._ready, Wire._on_body_grid_event, Wire._on_body_moved (core/terminal/wire.gd).
# Behavior & Mutations: Finds active GridWorld and connects cell_occupied / cell_freed listeners.
func _resolve_world_refs() -> void:
	var target_world: GridWorld = grid_body.grid_world if grid_body and grid_body.grid_world else null
	if not target_world and is_inside_tree():
		target_world = get_tree().get_first_node_in_group("grid_world") as GridWorld
	if target_world == _grid_world:
		return
	_disconnect_world_refs()
	_grid_world = target_world
	if _grid_world:
		_grid_world.cell_occupied.connect(_on_grid_changed)
		_grid_world.cell_freed.connect(_on_grid_changed)


# Callers: Wire._exit_tree, Wire._resolve_world_refs (core/terminal/wire.gd).
# Behavior & Mutations: Disconnects cell_occupied / cell_freed signals from _grid_world.
func _disconnect_world_refs() -> void:
	if _grid_world and is_instance_valid(_grid_world):
		if _grid_world.cell_occupied.is_connected(_on_grid_changed):
			_grid_world.cell_occupied.disconnect(_on_grid_changed)
		if _grid_world.cell_freed.is_connected(_on_grid_changed):
			_grid_world.cell_freed.disconnect(_on_grid_changed)
	_grid_world = null


# Callers: Wire._ready, Wire._on_body_grid_event, Wire._on_body_moved, Wire._on_grid_changed.
# Behavior & Mutations: Scans all 4 cardinal neighbors for Wires or connectable power components, then updates passing.connection_mask, sprite.frame, and sprite.rotation.
func _update_connections() -> void:
	var active_mask := 0
	if grid_body and grid_body.placed and _grid_world:
		var dirs := [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]
		for dir: Vector2i in dirs:
			var other_body := _grid_world.get_body_at(grid_body.grid_origin + dir)
			if not other_body or other_body == grid_body:
				continue
			if other_body.get_parent() is Wire:
				active_mask |= PowerPassingComponent.dir_to_bit(dir)
				continue
			var other_passing := _find_passing_on(other_body)
			if other_passing and other_passing.can_connect_dir(-dir):
				active_mask |= PowerPassingComponent.dir_to_bit(dir)

	var shape: Dictionary = SHAPE_TABLE.get(active_mask, SHAPE_TABLE[0])
	var new_mask: int = shape["mask"]
	var mask_changed := passing != null and passing.connection_mask != new_mask
	if passing:
		passing.connection_mask = new_mask
	if sprite:
		sprite.frame = shape["frame"]
		sprite.rotation = deg_to_rad(shape["deg"])
	if mask_changed and grid_body and grid_body.placed:
		var pn := get_tree().get_first_node_in_group("power_network") as PowerNetwork if is_inside_tree() else null
		if pn:
			pn.request_recompute()


# Callers: Wire._update_connections (core/terminal/wire.gd).
# Behavior & Mutations: Resolves PowerPassingComponent attached to body's parent entity; no state mutations.
func _find_passing_on(body: GridBody) -> PowerPassingComponent:
	var parent := body.get_parent()
	if not parent:
		return null
	var pc := parent.get_node_or_null("PowerPassingComponent") as PowerPassingComponent
	if pc:
		return pc
	for child in parent.get_children():
		if child is PowerPassingComponent:
			return child as PowerPassingComponent
	return null


# Callers: TooltipComponent power readout (core/components/tooltip_component.gd).
# Behavior & Mutations: Returns live voltage/port stats for the tooltip; no mutations.
func get_power_stats() -> Dictionary:
	if passing == null:
		return {}
	return {
		"Voltage": "%.1f V" % passing.node_voltage,
		"Resistance": "0 \u03a9",
	}
