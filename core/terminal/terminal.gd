class_name Terminal extends Node2D
## Thin root node — holds refs only. All behaviour lives in children.

const SOCKET_SCENE := preload("res://scenes/player/socket.tscn")
const PORT_SCENE   := preload("res://scenes/player/port.tscn")

# Rotation (radians) for each outward direction, assuming the port sprite
# points UP by default (adjust if your sprite faces a different direction).
const _DIR_ANGLE := {
	Vector2i.UP:    0.0,
	Vector2i.RIGHT: PI * 0.5,
	Vector2i.DOWN:  PI,
	Vector2i.LEFT:  PI * 1.5,
}

@onready var visual: NinePatchRect    = $Visual
@onready var grid_body: GridBody     = $GridBody
@onready var power_node: PowerNode   = $PowerNode
@onready var health: Health          = $Health
@onready var sockets_container: Node2D = $Sockets
@onready var ports_container: Node2D   = $Ports

var layout: TerminalLayout = null

# ---------------------------------------------------------------------------
# Public API
# ---------------------------------------------------------------------------

func setup(data: TerminalData, seed_val: int) -> void:
	layout = TerminalGenerator.generate(data, seed_val)

	grid_body.grid_size = data.size
	health.setup(data.max_health)
	# Size NinePatchRect to the full grid, centered on the node origin
	var pixel_size := Vector2(data.size * TerminalConstants.CELL_SIZE)
	visual.texture = data.texture
	visual.size    = pixel_size
	visual.position = pixel_size / -2.0
	visual.patch_margin_left   = data.patch_margin
	visual.patch_margin_top    = data.patch_margin
	visual.patch_margin_right  = data.patch_margin
	visual.patch_margin_bottom = data.patch_margin
	power_node.setup(layout)

	_clear_children(sockets_container)
	_clear_children(ports_container)

	for cell in layout.get_socket_cells():
		_spawn_socket(cell)

	for port_data in layout.get_ports():
		_spawn_port(port_data["cell"], port_data["dir"])

# ---------------------------------------------------------------------------
# Private
# ---------------------------------------------------------------------------

func _clear_children(container: Node) -> void:
	for child in container.get_children():
		child.queue_free()

func _spawn_socket(cell: Vector2i) -> void:
	var s: Socket = SOCKET_SCENE.instantiate()
	s.cell = cell
	s.position = _cell_center(cell)
	sockets_container.add_child(s)

func _spawn_port(cell: Vector2i, dir: Vector2i) -> void:
	var p: Port = PORT_SCENE.instantiate()
	p.cell = cell
	p.dir  = dir
	p.position = _cell_center(cell) + Vector2(dir) * TerminalConstants.CELL_SIZE
	p.rotation  = _DIR_ANGLE.get(dir, 0.0)
	ports_container.add_child(p)

## Returns the pixel centre of a grid cell, with the whole grid centred on the
## Terminal node's origin so Visual, Sockets, and Ports all share the same pivot.
func _cell_center(cell: Vector2i) -> Vector2:
	var half       := TerminalConstants.CELL_SIZE / 2.0
	var grid_offset := Vector2(layout.size * TerminalConstants.CELL_SIZE) / -2.0
	return grid_offset + Vector2(cell * TerminalConstants.CELL_SIZE) + Vector2(half, half)
