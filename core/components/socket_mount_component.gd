class_name SocketMountComponent extends Node
## Component that restricts a DraggableBody to only be placed on top of an empty Socket.

var current_socket: Socket = null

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
	if current_socket and is_instance_valid(current_socket):
		current_socket.set_plugin(null)
		current_socket = null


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
	if current_socket and is_instance_valid(current_socket):
		current_socket.set_plugin(null)
		current_socket = null


func _on_drag_ended(success: bool) -> void:
	if success and _pending_socket and is_instance_valid(_pending_socket):
		current_socket = _pending_socket
		current_socket.set_plugin(get_parent())
	elif _previous_socket and is_instance_valid(_previous_socket):
		current_socket = _previous_socket
		current_socket.set_plugin(get_parent())

	_previous_socket = null
	_pending_socket = null


func _find_empty_socket_at_cell(target_cell: Vector2i) -> Socket:
	if not _grid_body or not _grid_body.grid_world:
		return null

	var world := _grid_body.grid_world
	for node in get_tree().get_nodes_in_group("sockets"):
		var socket := node as Socket
		if socket and socket.is_empty() and socket.get_world_cell(world) == target_cell:
			return socket
	return null
