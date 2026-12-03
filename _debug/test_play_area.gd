extends Node2D
## Debug harness for PlayArea, MiniCoreSpawner, and Core health rules.

@onready var grid_world: GridWorld = $GridWorld
@onready var main_core: Core = $Entities/MainCore
@onready var entities: Node2D = $Entities
@onready var play_area: PlayArea = $Systems/PlayArea
@onready var spawner: MiniCoreSpawner = $Systems/MiniCoreSpawner
@onready var debug_overlay: Node2D = $DebugOverlay
@onready var info_label: Label = $InfoLabel

var current_debug_wave: int = 0
var _blocks: Dictionary = {} # Vector2i -> Node2D


func _ready() -> void:
	# Place main core at center of the 16x16 grid
	var start_cell := Vector2i(6, 6)
	if main_core and main_core.grid_body:
		main_core.grid_body.occupy_at(start_cell)
		main_core.global_position = grid_world.grid_to_world_center(
			start_cell,
			main_core.grid_body.cell_x_amount,
			main_core.grid_body.cell_y_amount
		)

	if main_core and main_core.health:
		main_core.health.changed.connect(_on_main_core_health_changed)

	grid_world.cell_occupied.connect(_on_grid_changed)
	grid_world.cell_freed.connect(_on_grid_changed)
	debug_overlay.draw.connect(_on_debug_overlay_draw)

	debug_overlay.queue_redraw()
	_update_label()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey:
		var key := event as InputEventKey
		if key.pressed and not key.echo:
			match key.physical_keycode:
				KEY_P:
					var r: Rect2i = play_area.get_rect()
					var edge: Vector2i = play_area.random_edge_cell()
					print("PlayArea rect: %s | random_edge_cell: %s" % [r, edge])
				KEY_M:
					spawner.spawn(current_debug_wave)
					_update_label()
				KEY_W:
					current_debug_wave += 1
					print("Emit wave_ended(%d)" % current_debug_wave)
					SignalBus.wave_ended.emit(current_debug_wave)
					_update_label()
				KEY_K:
					_kill_latest_mini_core()
					_update_label()
	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.pressed:
			var cell: Vector2i = grid_world.world_to_grid(get_global_mouse_position())
			if mb.button_index == MOUSE_BUTTON_LEFT:
				_place_block(cell)
			elif mb.button_index == MOUSE_BUTTON_RIGHT:
				_remove_block(cell)


func _place_block(cell: Vector2i) -> void:
	if not grid_world.can_occupy_area(cell, Vector2i.ONE):
		return

	var block := Node2D.new()
	block.name = "Block_%d_%d" % [cell.x, cell.y]

	var gb := GridBody.new()
	gb.name = "GridBody"
	gb.cell_x_amount = 1
	gb.cell_y_amount = 1
	gb.grid_world = grid_world
	block.add_child(gb)

	var rect_vis := ColorRect.new()
	rect_vis.color = Color(0.35, 0.55, 0.85, 0.8)
	rect_vis.size = Vector2(grid_world.cell_size - 4, grid_world.cell_size - 4)
	rect_vis.position = -rect_vis.size * 0.5
	rect_vis.mouse_filter = Control.MOUSE_FILTER_IGNORE
	block.add_child(rect_vis)

	entities.add_child(block)
	gb.occupy_at(cell)
	block.global_position = grid_world.grid_to_world_center(cell, 1, 1)
	_blocks[cell] = block


func _remove_block(cell: Vector2i) -> void:
	if not _blocks.has(cell):
		return
	var block: Node2D = _blocks[cell]
	_blocks.erase(cell)
	if is_instance_valid(block):
		block.queue_free()


func _kill_latest_mini_core() -> void:
	var children := entities.get_children()
	for i in range(children.size() - 1, -1, -1):
		var child: Node = children[i]
		if child is Core and not child.is_main and not child.is_queued_for_deletion():
			var mc := child as Core
			if mc.health:
				mc.health.damage(mc.health.hp)
			return
	print("No alive mini core to kill.")


func _on_grid_changed(_cell: Vector2i, _body: GridBody) -> void:
	debug_overlay.queue_redraw()
	_update_label()


func _on_main_core_health_changed(current: float, maximum: float) -> void:
	print("Main Core Health: %.0f / %.0f" % [current, maximum])
	_update_label()


func _on_debug_overlay_draw() -> void:
	var r: Rect2i = play_area.get_rect()
	var top_left: Vector2 = grid_world.grid_to_world_top_left(r.position)
	var rect_size: Vector2 = Vector2(r.size * grid_world.cell_size)
	debug_overlay.draw_rect(Rect2(debug_overlay.to_local(top_left), rect_size), Color(0.2, 0.9, 0.4, 0.9), false, 2.0)


func _update_label() -> void:
	if not info_label or not main_core or not main_core.health:
		return
	var r: Rect2i = play_area.get_rect()
	info_label.text = "Wave: %d | Main Core HP: %.0f / %.0f | PlayArea: %s\n[LMB] Place Block  [RMB] Remove Block\n[P] Print Rect & Edge  [W] Wave Ended  [M] Spawn MiniCore  [K] Kill Latest MiniCore" % [
		current_debug_wave,
		main_core.health.hp,
		main_core.health.max_hp,
		r,
	]
