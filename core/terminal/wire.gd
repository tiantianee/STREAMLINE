class_name Wire extends Node2D
## Smart-facing power wire that defaults to horizontal (Left/Right) when isolated,
## auto-faces/forks toward adjacent Wires and EnergyComponents, and updates its sprite frame & rotation.

const SHAPE_TABLE: Dictionary = {
	0: {"mask": EnergyComponent.DIR_LEFT | EnergyComponent.DIR_RIGHT, "frame": 0, "deg": 90.0},
	EnergyComponent.DIR_UP: {"mask": EnergyComponent.DIR_UP | EnergyComponent.DIR_DOWN, "frame": 0, "deg": 0.0},
	EnergyComponent.DIR_DOWN: {"mask": EnergyComponent.DIR_UP | EnergyComponent.DIR_DOWN, "frame": 0, "deg": 0.0},
	EnergyComponent.DIR_UP | EnergyComponent.DIR_DOWN: {"mask": EnergyComponent.DIR_UP | EnergyComponent.DIR_DOWN, "frame": 0, "deg": 0.0},
	EnergyComponent.DIR_LEFT: {"mask": EnergyComponent.DIR_LEFT | EnergyComponent.DIR_RIGHT, "frame": 0, "deg": 90.0},
	EnergyComponent.DIR_RIGHT: {"mask": EnergyComponent.DIR_LEFT | EnergyComponent.DIR_RIGHT, "frame": 0, "deg": 90.0},
	EnergyComponent.DIR_LEFT | EnergyComponent.DIR_RIGHT: {"mask": EnergyComponent.DIR_LEFT | EnergyComponent.DIR_RIGHT, "frame": 0, "deg": 90.0},
	EnergyComponent.DIR_UP | EnergyComponent.DIR_RIGHT: {"mask": EnergyComponent.DIR_UP | EnergyComponent.DIR_RIGHT, "frame": 1, "deg": 0.0},
	EnergyComponent.DIR_RIGHT | EnergyComponent.DIR_DOWN: {"mask": EnergyComponent.DIR_RIGHT | EnergyComponent.DIR_DOWN, "frame": 1, "deg": 90.0},
	EnergyComponent.DIR_DOWN | EnergyComponent.DIR_LEFT: {"mask": EnergyComponent.DIR_DOWN | EnergyComponent.DIR_LEFT, "frame": 1, "deg": 180.0},
	EnergyComponent.DIR_LEFT | EnergyComponent.DIR_UP: {"mask": EnergyComponent.DIR_LEFT | EnergyComponent.DIR_UP, "frame": 1, "deg": 270.0},
	EnergyComponent.DIR_UP | EnergyComponent.DIR_RIGHT | EnergyComponent.DIR_LEFT: {"mask": EnergyComponent.DIR_UP | EnergyComponent.DIR_RIGHT | EnergyComponent.DIR_LEFT, "frame": 3, "deg": 0.0},
	EnergyComponent.DIR_UP | EnergyComponent.DIR_RIGHT | EnergyComponent.DIR_DOWN: {"mask": EnergyComponent.DIR_UP | EnergyComponent.DIR_RIGHT | EnergyComponent.DIR_DOWN, "frame": 3, "deg": 90.0},
	EnergyComponent.DIR_RIGHT | EnergyComponent.DIR_DOWN | EnergyComponent.DIR_LEFT: {"mask": EnergyComponent.DIR_RIGHT | EnergyComponent.DIR_DOWN | EnergyComponent.DIR_LEFT, "frame": 3, "deg": 180.0},
	EnergyComponent.DIR_DOWN | EnergyComponent.DIR_LEFT | EnergyComponent.DIR_UP: {"mask": EnergyComponent.DIR_DOWN | EnergyComponent.DIR_LEFT | EnergyComponent.DIR_UP, "frame": 3, "deg": 270.0},
	EnergyComponent.DIR_ALL: {"mask": EnergyComponent.DIR_ALL, "frame": 2, "deg": 0.0},
}

@onready var sprite: Sprite2D = get_node_or_null("Sprite2D") as Sprite2D
@onready var grid_body: GridBody = get_node_or_null("GridBody") as GridBody
@onready var draggable_body: DraggableBody = get_node_or_null("DraggableBody") as DraggableBody
@onready var energy: EnergyComponent = get_node_or_null("EnergyComponent") as EnergyComponent
@onready var tooltip: TooltipComponent = get_node_or_null("TooltipComponent") as TooltipComponent

var _grid_world: GridWorld = null


# Callers: Godot Engine (on node ready).
# Behavior & Mutations: Connects EnergyComponent, GridBody, and GridWorld signals, and applies initial horizontal wire state.
func _ready() -> void:
	if energy:
		energy.connection_mask = EnergyComponent.DIR_LEFT | EnergyComponent.DIR_RIGHT
		energy.charge_changed.connect(_on_charge_changed)
		_on_charge_changed(energy.charge)

	if grid_body:
		grid_body.placed_in_grid.connect(_on_body_grid_event)
		grid_body.moved_in_grid.connect(_on_body_moved)
		grid_body.removed_from_grid.connect(_on_body_grid_event)

	if draggable_body:
		draggable_body.drag_started.connect(_refresh_charge_visual)
		draggable_body.drag_ended.connect(_on_drag_ended)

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


# Callers: EnergyComponent.charge_changed (core/components/energy_component.gd), Wire._refresh_charge_visual (core/terminal/wire.gd).
# Behavior & Mutations: Updates sprite modulate to show powered vs unpowered state; only darkens while placed on the grid and not being dragged.
func _on_charge_changed(new_charge: int) -> void:
	if not sprite:
		return
	var is_dragging := draggable_body != null and draggable_body.is_dragging()
	var settled := grid_body != null and grid_body.placed and not is_dragging
	sprite.modulate = Color.WHITE if new_charge > 0 or not settled else Color(0.55, 0.55, 0.6, 1.0)


# Callers: GridBody placement signals, DraggableBody.drag_started (core/terminal/wire.gd).
# Behavior & Mutations: Re-applies the charge visual after placement or drag state changes.
func _refresh_charge_visual() -> void:
	if energy:
		_on_charge_changed(energy.charge)


# Callers: DraggableBody.drag_ended (core/terminal/draggable_body.gd).
# Behavior & Mutations: Re-applies the charge visual once the drop settles.
func _on_drag_ended(_success: bool) -> void:
	_refresh_charge_visual()


# Callers: GridBody.placed_in_grid, GridBody.removed_from_grid (core/terminal/grid_body.gd).
# Behavior & Mutations: Re-resolves GridWorld and updates sprite frame, rotation, and connection_mask.
func _on_body_grid_event(_origin: Vector2i) -> void:
	_resolve_world_refs()
	_update_connections()
	_refresh_charge_visual()


# Callers: GridBody.moved_in_grid (core/terminal/grid_body.gd).
# Behavior & Mutations: Re-resolves GridWorld and updates sprite frame, rotation, and connection_mask.
func _on_body_moved(_from_origin: Vector2i, _to_origin: Vector2i) -> void:
	_resolve_world_refs()
	_update_connections()
	_refresh_charge_visual()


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
# Behavior & Mutations: Scans all 4 cardinal neighbors for Wires or connectable EnergyComponents, then updates energy.connection_mask, sprite.frame, and sprite.rotation.
func _update_connections() -> void:
	var active_mask := 0
	if grid_body and grid_body.placed and _grid_world:
		var dirs := [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]
		for dir: Vector2i in dirs:
			var other_body := _grid_world.get_body_at(grid_body.grid_origin + dir)
			if not other_body or other_body == grid_body:
				continue
			if other_body.get_parent() is Wire:
				active_mask |= EnergyComponent.dir_to_bit(dir)
				continue
			var other_energy := _find_energy_on(other_body)
			if other_energy and other_energy.can_connect_dir(-dir):
				active_mask |= EnergyComponent.dir_to_bit(dir)

	var shape: Dictionary = SHAPE_TABLE.get(active_mask, SHAPE_TABLE[0])
	var new_mask: int = shape["mask"]
	var mask_changed := energy != null and energy.connection_mask != new_mask
	if energy:
		energy.connection_mask = new_mask
	if sprite:
		sprite.frame = shape["frame"]
		sprite.rotation = deg_to_rad(shape["deg"])
	if mask_changed and grid_body and grid_body.placed:
		var pn := get_tree().get_first_node_in_group("power_network") as PowerNetwork if is_inside_tree() else null
		if pn:
			pn.request_recompute()


# Callers: Wire._update_connections (core/terminal/wire.gd).
# Behavior & Mutations: Resolves EnergyComponent attached to body's parent entity; no state mutations.
func _find_energy_on(body: GridBody) -> EnergyComponent:
	var parent := body.get_parent()
	if not parent:
		return null
	var ec := parent.get_node_or_null("EnergyComponent") as EnergyComponent
	if ec:
		return ec
	for child in parent.get_children():
		if child is EnergyComponent:
			return child as EnergyComponent
	return null
