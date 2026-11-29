class_name TerminalGenerator
## Pure-static generator. Same data + same seed always produces the same layout.
## Never uses Array.shuffle() or the global RNG.

static func generate(data: TerminalData, seed_val: int) -> TerminalLayout:
	var layout := TerminalLayout.new()
	layout.size = data.size
	layout.seed = seed_val

	var rng := RandomNumberGenerator.new()
	rng.seed = seed_val

	var sz := data.size
	var total_cells := sz.x * sz.y
	var ring_len := TerminalLayout.ring_length(sz)

	# -----------------------------------------------------------------------
	# Sockets
	# -----------------------------------------------------------------------
	if total_cells == 1:
		# 1x1 always has exactly 1 socket
		layout.socket_mask = 1
	else:
		var full_cell_mask := (1 << total_cells) - 1
		var smask := rng.randi() & full_cell_mask
		# Ensure at least min_sockets bits set
		var min_s := clampi(data.min_sockets, 1, total_cells)
		smask = _ensure_min_bits(smask, min_s, total_cells, rng, full_cell_mask)
		layout.socket_mask = smask

	# -----------------------------------------------------------------------
	# Ports
	# -----------------------------------------------------------------------
	if ring_len == 4:
		# 1x1 always has all 4 ports
		layout.port_mask = 0b1111
	else:
		var full_ring_mask := (1 << ring_len) - 1
		var pmask := rng.randi() & full_ring_mask
		var min_p := clampi(data.min_ports, 1, ring_len)
		pmask = _ensure_min_bits(pmask, min_p, ring_len, rng, full_ring_mask)
		layout.port_mask = pmask

	return layout

# ---------------------------------------------------------------------------
# Private helpers
# ---------------------------------------------------------------------------

## Guarantee that `mask` has at least `min_bits` set among the lowest
## `total_bits` bits. Sets random extra bits using `rng` if needed.
## `full_mask` = (1 << total_bits) - 1
static func _ensure_min_bits(
		mask: int, min_bits: int, total_bits: int,
		rng: RandomNumberGenerator, full_mask: int) -> int:
	while TerminalLayout.count_bits(mask) < min_bits:
		# pick a random clear bit and set it
		var bit := rng.randi_range(0, total_bits - 1)
		mask |= (1 << bit)
	return mask & full_mask
