class_name TerminalLayout extends Resource
## Runtime-generated layout describing which cells have sockets and which
## perimeter edges have ports. Stored in bit masks for compact representation.
##
## socket_mask : bit (x + y*size.x) is set when that cell has a socket.
## port_mask   : bits go clockwise around the perimeter starting at top-left:
##               top    -> size.x bits, left-to-right
##               right  -> size.y bits, top-to-bottom
##               bottom -> size.x bits, right-to-left
##               left   -> size.y bits, bottom-to-top

@export var size: Vector2i = Vector2i.ONE
@export var seed: int = 0
@export var socket_mask: int = 0
@export var port_mask: int = 0

# ---------------------------------------------------------------------------
# Static helpers
# ---------------------------------------------------------------------------

## Total perimeter edge count for a given size.
static func ring_length(sz: Vector2i) -> int:
	return 2 * (sz.x + sz.y)

## Cell index in the socket mask.
static func cell_index(cell: Vector2i, sz: Vector2i) -> int:
	return cell.x + cell.y * sz.x

## Perimeter (ring) index for a given cell face (cell + dir).
## Returns -1 if the face is not on the perimeter.
## Ring order (clockwise from top-left corner):
##   top    [0 .. size.x-1]          : y==0,          dir == Vector2i.UP
##   right  [size.x .. size.x+size.y-1]: x==size.x-1,  dir == Vector2i.RIGHT
##   bottom [size.x+size.y .. 2*size.x+size.y-1]: y==size.y-1, dir == Vector2i.DOWN
##   left   [2*size.x+size.y .. 2*size.x+2*size.y-1]: x==0,   dir == Vector2i.LEFT
static func edge_index(cell: Vector2i, dir: Vector2i, sz: Vector2i) -> int:
	if dir == Vector2i.UP and cell.y == 0:
		return cell.x                           # 0 .. sx-1
	if dir == Vector2i.RIGHT and cell.x == sz.x - 1:
		return sz.x + cell.y                    # sx .. sx+sy-1
	if dir == Vector2i.DOWN and cell.y == sz.y - 1:
		return sz.x + sz.y + (sz.x - 1 - cell.x)  # sx+sy .. 2sx+sy-1
	if dir == Vector2i.LEFT and cell.x == 0:
		return 2 * sz.x + sz.y + (sz.y - 1 - cell.y)  # 2sx+sy .. 2sx+2sy-1
	return -1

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

func has_port(cell: Vector2i, dir: Vector2i) -> bool:
	var idx := edge_index(cell, dir, size)
	if idx < 0:
		return false
	return (port_mask >> idx) & 1 == 1

func get_socket_cells() -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	for y in range(size.y):
		for x in range(size.x):
			var cell := Vector2i(x, y)
			if has_socket(cell):
				result.append(cell)
	return result

func get_ports() -> Array[Dictionary]:
	var dirs := [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]
	var result: Array[Dictionary] = []
	for y in range(size.y):
		for x in range(size.x):
			var cell := Vector2i(x, y)
			for dir in dirs:
				if has_port(cell, dir):
					result.append({"cell": cell, "dir": dir})
	return result

# ---------------------------------------------------------------------------
# Debug visualisation
# ---------------------------------------------------------------------------

func debug_string() -> String:
	# Build a grid with header/footer rows for top and bottom ports.
	# Each cell row also shows left/right port markers.
	# Example for 2x2:
	#   T0 T1
	# L1 S  .  R0
	# L0 .  S  R1
	#   B1 B0
	var lines: Array[String] = []

	# --- Top port row ---
	var top_str := "   "   # left margin
	for x in range(size.x):
		var cell := Vector2i(x, 0)
		if has_port(cell, Vector2i.UP):
			var idx := edge_index(cell, Vector2i.UP, size)
			top_str += "T%-2d" % idx
		else:
			top_str += " --"
	lines.append(top_str)

	# --- Cell rows ---
	for y in range(size.y):
		var row := ""
		# Left port
		var lcell := Vector2i(0, y)
		if has_port(lcell, Vector2i.LEFT):
			var idx := edge_index(lcell, Vector2i.LEFT, size)
			row += "L%-2d" % idx
		else:
			row += " --"
		# Cells
		for x in range(size.x):
			if has_socket(Vector2i(x, y)):
				row += " S "
			else:
				row += " . "
		# Right port
		var rcell := Vector2i(size.x - 1, y)
		if has_port(rcell, Vector2i.RIGHT):
			var idx := edge_index(rcell, Vector2i.RIGHT, size)
			row += "R%-2d" % idx
		else:
			row += " --"
		lines.append(row)

	# --- Bottom port row ---
	var bot_str := "   "
	for x in range(size.x):
		# bottom ring goes right-to-left, so display left-to-right for readability
		var cell := Vector2i(x, size.y - 1)
		if has_port(cell, Vector2i.DOWN):
			var idx := edge_index(cell, Vector2i.DOWN, size)
			bot_str += "B%-2d" % idx
		else:
			bot_str += " --"
	lines.append(bot_str)

	return "\n".join(lines)
