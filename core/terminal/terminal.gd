class_name Terminal extends Node2D
## Thin root node — holds refs only. All behaviour lives in children.

const SOCKET_SCENE := preload("res://scenes/player/socket.tscn")

@onready var visual: NinePatchRect = $Visual
@onready var grid_body: GridBody = $GridBody
@onready var health: Health = $Health
@onready var sockets_container: Node2D = $Sockets
@onready var draggable_body: DraggableBody = $DraggableBody if has_node("DraggableBody") else null
@onready var energy: EnergyComponent = $EnergyComponent if has_node("EnergyComponent") else null

var layout: TerminalLayout = null
var _dragged_plugins: Array[Dictionary] = []
var _dragging_plugins_active: bool = false
var _drag_base_scale: Vector2 = Vector2.ONE


# Callers: Godot Engine (on node ready).
# Behavior & Mutations: Connects EnergyComponent and DraggableBody signals and updates initial energy drop.
func _ready() -> void:
	if energy:
		energy.charge_changed.connect(_on_charge_changed)
		_update_energy_drop()
	if draggable_body:
		draggable_body.drag_started.connect(_on_drag_started)


# Callers: Godot Engine (every frame).
# Behavior & Mutations: Keeps mounted plugins aligned with their sockets while Terminal is dragged or snapping/reverting.
func _process(_delta: float) -> void:
	if not _dragging_plugins_active:
		return
	_sync_dragged_plugins()
	var still_moving := draggable_body != null and (draggable_body.is_dragging() or draggable_body.is_animating())
	if not still_moving:
		_finish_dragged_plugins()


# ---------------------------------------------------------------------------
# Public API
# ---------------------------------------------------------------------------

func setup(data: TerminalData, seed_val: int) -> void:
	layout = TerminalGenerator.generate(data, seed_val)

	grid_body.grid_size = layout.size
	health.setup(data.max_health)

	# Size NinePatchRect to the full grid, centered on the node origin
	var pixel_size := Vector2(layout.size * TerminalConstants.CELL_SIZE)
	visual.texture = data.texture
	visual.size = pixel_size
	visual.position = pixel_size / -2.0
	visual.patch_margin_left = data.patch_margin
	visual.patch_margin_top = data.patch_margin
	visual.patch_margin_right = data.patch_margin
	visual.patch_margin_bottom = data.patch_margin

	_clear_children(sockets_container)

	for cell in layout.get_socket_cells():
		_spawn_socket(cell)

	_update_energy_drop()


func get_socket_count() -> int:
	return sockets_container.get_child_count() if sockets_container else 0


func get_plugged_socket_count() -> int:
	var count := 0
	if sockets_container:
		for socket: Socket in sockets_container.get_children():
			if not socket.is_empty():
				count += 1
	return count


# ---------------------------------------------------------------------------
# Private / Internal
# ---------------------------------------------------------------------------

func _clear_children(container: Node) -> void:
	if not container:
		return
	for child in container.get_children():
		child.queue_free()


func _spawn_socket(cell: Vector2i) -> void:
	var s: Socket = SOCKET_SCENE.instantiate()
	s.cell = cell
	s.position = _cell_center(cell)
	s.set_powered(energy != null and energy.charge > 0)
	s.plugin_changed.connect(_on_socket_plugin_changed)
	sockets_container.add_child(s)


func _on_socket_plugin_changed(_plugin: Node) -> void:
	_update_energy_drop()


# Callers: DraggableBody.drag_started (core/terminal/draggable_body.gd).
# Behavior & Mutations: Captures all currently mounted socket plugins and lifts their z_index to follow the Terminal during drag.
func _on_drag_started() -> void:
	if _dragging_plugins_active:
		_finish_dragged_plugins()
	_dragged_plugins.clear()
	if not sockets_container:
		return

	_drag_base_scale = scale if scale != Vector2.ZERO else Vector2.ONE
	var lifted_z := (draggable_body.drag_z_index + 1) if draggable_body else (z_index + 1)
	for child in sockets_container.get_children():
		var socket := child as Socket
		if not socket or socket.is_empty():
			continue
		var plugin := socket.plugin as Node2D
		if not plugin or not is_instance_valid(plugin):
			continue
		_dragged_plugins.append({
			"plugin": plugin,
			"socket": socket,
			"orig_z": plugin.z_index,
			"orig_scale": plugin.scale,
			"orig_rot": plugin.rotation,
		})
		plugin.z_index = lifted_z

	_dragging_plugins_active = not _dragged_plugins.is_empty()
	if _dragging_plugins_active:
		_sync_dragged_plugins()


# Callers: Terminal._process, Terminal._on_drag_started (core/terminal/terminal.gd).
# Behavior & Mutations: Updates global_position, scale, and rotation of each mounted plugin to follow its socket.
func _sync_dragged_plugins() -> void:
	var scale_ratio := Vector2(
		scale.x / maxf(_drag_base_scale.x, 0.0001),
		scale.y / maxf(_drag_base_scale.y, 0.0001)
	)
	for entry in _dragged_plugins:
		var plugin: Node2D = entry["plugin"]
		var socket: Socket = entry["socket"]
		if not is_instance_valid(plugin) or not is_instance_valid(socket):
			continue
		plugin.global_position = socket.global_position
		plugin.scale = entry["orig_scale"] * scale_ratio
		plugin.rotation = entry["orig_rot"] + rotation


# Callers: Terminal._process, Terminal._on_drag_started (core/terminal/terminal.gd).
# Behavior & Mutations: Restores original z_index, scale, and rotation for each dragged plugin and snaps to final socket position.
func _finish_dragged_plugins() -> void:
	for entry in _dragged_plugins:
		var plugin: Node2D = entry["plugin"]
		var socket: Socket = entry["socket"]
		if not is_instance_valid(plugin):
			continue
		plugin.z_index = entry["orig_z"]
		plugin.scale = entry["orig_scale"]
		plugin.rotation = entry["orig_rot"]
		if is_instance_valid(socket):
			plugin.global_position = socket.global_position
	_dragged_plugins.clear()
	_dragging_plugins_active = false


func _update_energy_drop() -> void:
	if energy:
		energy.drop = get_plugged_socket_count()
		if not is_inside_tree():
			return
		var pn := get_tree().get_first_node_in_group("power_network") as PowerNetwork
		if pn:
			pn.request_recompute()


# Callers: EnergyComponent.charge_changed (core/components/energy_component.gd).
# Behavior & Mutations: Forwards powered state to child Socket nodes (unplaced/placed darkening is handled by EnergyComponent).
func _on_charge_changed(new_charge: int) -> void:
	var is_powered := new_charge > 0
	if sockets_container:
		for child in sockets_container.get_children():
			if child is Socket:
				(child as Socket).set_powered(is_powered)


## Returns the pixel centre of a grid cell, with the whole grid centred on the
## Terminal node's origin so Visual and Sockets share the same pivot.
func _cell_center(cell: Vector2i) -> Vector2:
	var half := TerminalConstants.CELL_SIZE / 2.0
	var grid_offset := Vector2(layout.size * TerminalConstants.CELL_SIZE) / -2.0
	return grid_offset + Vector2(cell * TerminalConstants.CELL_SIZE) + Vector2(half, half)
