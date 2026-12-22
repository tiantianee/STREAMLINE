class_name SocketMountComponent extends Node
## Component that restricts a DraggableBody to only be placed on top of an empty Socket,
## and relays the mounted socket's power state via `power_changed`.

signal power_changed(is_powered: bool)

@export_group("Unpowered Visual")
## If true, darkens the plugin while it is mounted on an unpowered socket.
@export var darken_when_unpowered: bool = true
## Modulate applied to the plugin while its socket is unpowered.
@export var unpowered_modulate: Color = Color(0.55, 0.55, 0.6, 1.0)

var current_socket: Socket = null
var is_powered: bool = false
## Voltage relayed from the mounted socket (for tooltip readouts).
var voltage: float = 0.0

var _draggable: DraggableBody = null
var _grid_body: GridBody = null
var _previous_socket: Socket = null
var _pending_socket: Socket = null


func _ready() -> void:
	var parent := get_parent()
	if not parent:
		return

	_draggable = parent.get_node_or_null("DraggableBody") as DraggableBody
	_grid_body = parent.get_node_or_null("GridBody") as GridBody

	if _draggable:
		_draggable.occupy_grid_on_drop = false
		_draggable.drop_validator = _can_drop_at_cell
		_draggable.drag_started.connect(_on_drag_started)
		_draggable.drag_ended.connect(_on_drag_ended)


func _exit_tree() -> void:
	_detach_socket()


func _attach_socket(socket: Socket) -> void:
	_detach_socket()
	current_socket = socket
	current_socket.set_plugin(get_parent())
	current_socket.power_changed.connect(_on_socket_power_changed)
	voltage = current_socket.voltage
	_set_powered(current_socket.powered)


func _detach_socket() -> void:
	if current_socket and is_instance_valid(current_socket):
		if current_socket.power_changed.is_connected(_on_socket_power_changed):
			current_socket.power_changed.disconnect(_on_socket_power_changed)
		current_socket.set_plugin(null)
	current_socket = null
	voltage = 0.0
	_set_powered(false)


func _on_socket_power_changed(powered: bool) -> void:
	voltage = current_socket.voltage if current_socket else 0.0
	_set_powered(powered)


func _set_powered(value: bool) -> void:
	_apply_power_visual(value)
	if is_powered == value:
		return
	is_powered = value
	power_changed.emit(is_powered)


# Callers: SocketMountComponent._set_powered (core/components/socket_mount_component.gd).
# Behavior & Mutations: Darkens the plugin root while it is on an unpowered socket and not being dragged; restores it otherwise.
func _apply_power_visual(powered: bool) -> void:
	var plugin_root := get_parent() as CanvasItem
	if not plugin_root:
		return
	var is_dragging := _draggable != null and _draggable.is_dragging()
	var should_darken := darken_when_unpowered and current_socket != null and not powered and not is_dragging
	plugin_root.modulate = unpowered_modulate if should_darken else Color.WHITE


func _can_drop_at_cell(target_cell: Vector2i) -> bool:
	var socket := _find_empty_socket_at_cell(target_cell)
	if socket:
		_pending_socket = socket
		return true
	_pending_socket = null
	return false


func _on_drag_started() -> void:
	_previous_socket = current_socket
	_pending_socket = null
	_detach_socket()


func _on_drag_ended(success: bool) -> void:
	if success and _pending_socket and is_instance_valid(_pending_socket):
		_attach_socket(_pending_socket)
	elif _previous_socket and is_instance_valid(_previous_socket):
		_attach_socket(_previous_socket)

	_previous_socket = null
	_pending_socket = null


# Callers: SocketMountComponent._can_drop_at_cell (core/components/socket_mount_component.gd).
# Behavior & Mutations: Finds an empty Socket at target_cell when inside the scene tree; no state mutations.
func _find_empty_socket_at_cell(target_cell: Vector2i) -> Socket:
	if not _grid_body or not _grid_body.grid_world or not is_inside_tree():
		return null

	var world := _grid_body.grid_world
	for node in get_tree().get_nodes_in_group("sockets"):
		var socket := node as Socket
		if socket and socket.is_empty() and socket.get_world_cell(world) == target_cell:
			return socket
	return null
