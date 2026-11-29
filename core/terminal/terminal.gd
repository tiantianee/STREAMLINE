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

@onready var visual: Sprite2D        = $Visual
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
	visual.texture = data.texture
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
	s.position = Vector2(cell) * TerminalConstants.CELL_SIZE
	sockets_container.add_child(s)

func _spawn_port(cell: Vector2i, dir: Vector2i) -> void:
	var p: Port = PORT_SCENE.instantiate()
	p.cell = cell
	p.dir  = dir
	# Place at the midpoint of the cell edge
	var cs  := float(TerminalConstants.CELL_SIZE)
	var cx  := (cell.x + 0.5) * cs
	var cy  := (cell.y + 0.5) * cs
	p.position = Vector2(cx + dir.x * cs * 0.5, cy + dir.y * cs * 0.5)
	p.rotation  = _DIR_ANGLE.get(dir, 0.0)
	ports_container.add_child(p)
