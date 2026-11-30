class_name Terminal extends Node2D
## Thin root node — holds refs only. All behaviour lives in children.

const SOCKET_SCENE := preload("res://scenes/player/socket.tscn")

@onready var visual: NinePatchRect = $Visual
@onready var grid_body: GridBody = $GridBody
@onready var health: Health = $Health
@onready var sockets_container: Node2D = $Sockets
@onready var draggable_body: DraggableBody = $DraggableBody if has_node("DraggableBody") else null
@onready var energy: EnergyComponent = $EnergyComponent if has_node("EnergyComponent") else null
@onready var tooltip: TooltipComponent = $TooltipComponent if has_node("TooltipComponent") else null

var layout: TerminalLayout = null


func _ready() -> void:
	if energy:
		energy.charge_changed.connect(_on_charge_changed)
		_update_energy_drop()
	if tooltip:
		tooltip.stats_provider = _get_tooltip_stats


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

	if tooltip:
		tooltip.title = "Terminal [%s] (%dx%d)" % [data.id, layout.size.x, layout.size.y]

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

func _get_tooltip_stats() -> Dictionary:
	var stats := {}
	if grid_body:
		stats["Grid Cell"] = str(grid_body.grid_origin) if grid_body.placed else "Unplaced"
		stats["Size"] = "%dx%d" % [grid_body.cell_x_amount, grid_body.cell_y_amount]

	if energy:
		if energy.is_source():
			stats["Source Power"] = str(energy.source_strength)
		stats["Charge"] = "%d (Output: %d)" % [energy.charge, energy.get_output()]
		if energy.drop > 0:
			stats["Consumption"] = str(energy.drop)
		stats["Conducts"] = "Yes" if energy.conducts else "No"

	if sockets_container:
		stats["Sockets"] = "%d / %d" % [get_plugged_socket_count(), get_socket_count()]

	if health:
		stats["HP"] = "%.0f / %.0f" % [health.hp, health.max_hp]

	return stats


func _clear_children(container: Node) -> void:
	if not container:
		return
	for child in container.get_children():
		child.queue_free()


func _spawn_socket(cell: Vector2i) -> void:
	var s: Socket = SOCKET_SCENE.instantiate()
	s.cell = cell
	s.position = _cell_center(cell)
	s.plugin_changed.connect(_on_socket_plugin_changed)
	sockets_container.add_child(s)


func _on_socket_plugin_changed(_plugin: Node) -> void:
	_update_energy_drop()


func _update_energy_drop() -> void:
	if energy:
		energy.drop = get_plugged_socket_count()
		var pn := get_tree().get_first_node_in_group("power_network") as PowerNetwork
		if pn:
			pn.request_recompute()


func _on_charge_changed(new_charge: int) -> void:
	if visual:
		visual.modulate = Color.WHITE if new_charge > 0 else Color(0.8, 0.8, 0.8, 1.0)


## Returns the pixel centre of a grid cell, with the whole grid centred on the
## Terminal node's origin so Visual and Sockets share the same pivot.
func _cell_center(cell: Vector2i) -> Vector2:
	var half := TerminalConstants.CELL_SIZE / 2.0
	var grid_offset := Vector2(layout.size * TerminalConstants.CELL_SIZE) / -2.0
	return grid_offset + Vector2(cell * TerminalConstants.CELL_SIZE) + Vector2(half, half)
