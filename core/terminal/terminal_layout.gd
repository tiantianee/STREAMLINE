class_name TerminalLayout extends Resource
## Runtime-generated layout describing which cells have sockets.
## Stored in bit masks for compact representation.
##
## socket_mask : bit (x + y*size.x) is set when that cell has a socket.

@export var size: Vector2i = Vector2i.ONE
@export var seed: int = 0
@export var socket_mask: int = 0

# ---------------------------------------------------------------------------
# Static helpers
# ---------------------------------------------------------------------------

## Cell index in the socket mask.
static func cell_index(cell: Vector2i, sz: Vector2i) -> int:
	return cell.x + cell.y * sz.x

## Number of set bits in mask.
static func count_bits(mask: int) -> int:
	var n := 0
	var m := mask
	while m:
		n += m & 1
		m >>= 1
	return n

# ---------------------------------------------------------------------------
# Instance queries
# ---------------------------------------------------------------------------

func has_socket(cell: Vector2i) -> bool:
	if cell.x < 0 or cell.y < 0 or cell.x >= size.x or cell.y >= size.y:
		return false
	var idx := cell_index(cell, size)
	return (socket_mask >> idx) & 1 == 1

func get_socket_cells() -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	for y in range(size.y):
		for x in range(size.x):
			var cell := Vector2i(x, y)
			if has_socket(cell):
				result.append(cell)
	return result

# ---------------------------------------------------------------------------
# Debug visualisation
# ---------------------------------------------------------------------------

func debug_string() -> String:
	var lines: Array[String] = []
	for y in range(size.y):
		var row := ""
		for x in range(size.x):
			if has_socket(Vector2i(x, y)):
				row += " S "
			else:
				row += " . "
		lines.append(row)
	return "\n".join(lines)
