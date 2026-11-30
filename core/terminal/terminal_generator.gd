class_name TerminalGenerator
## Pure-static generator. Same data + same seed always produces the same layout.
## Never uses Array.shuffle() or the global RNG.

static func generate(data: TerminalData, seed_val: int) -> TerminalLayout:
	var layout := TerminalLayout.new()
	layout.seed = seed_val

	var rng := RandomNumberGenerator.new()
	rng.seed = seed_val

	# Determine size (fixed or randomized)
	var sz := data.size
	if data.randomize_size:
		if not data.allowed_sizes.is_empty():
			sz = data.allowed_sizes[rng.randi_range(0, data.allowed_sizes.size() - 1)]
		else:
			var min_x := mini(data.min_size.x, data.max_size.x)
			var max_x := maxi(data.min_size.x, data.max_size.x)
			var min_y := mini(data.min_size.y, data.max_size.y)
			var max_y := maxi(data.min_size.y, data.max_size.y)
			sz = Vector2i(rng.randi_range(min_x, max_x), rng.randi_range(min_y, max_y))

	layout.size = sz
	var total_cells := sz.x * sz.y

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
