class_name DraggableBody extends Node
## Component enabling hold-to-drag interaction for a 2D entity on a GridWorld.

signal hold_started()
signal hold_cancelled()
signal drag_started()
signal drag_ended(success: bool)

static var _active_body: DraggableBody = null

@export_group("Drag Settings")
@export var enabled: bool = true
## Duration in seconds the player must hold before dragging begins.
@export var hold_timer: float = 0.5
## Duration for smooth return animation on drop failure.
@export var return_duration: float = 0.2
## Duration for smooth snap animation on drop success.
@export var snap_duration: float = 0.1
## If false, skips GridBody.occupy_at() on drop (used when mounting onto another entity like a Socket).
@export var occupy_grid_on_drop: bool = true

@export_group("Progress Bar")
## Assign a ProgressBar or TextureProgressBar from the scene.
@export var progress_bar: Range
## Seconds to wait before showing the hold progress bar so quick clicks don't flash it.
@export var progress_bar_delay: float = 0.15
## Offset from mouse cursor when displaying progress bar like a tooltip.
@export var progress_bar_offset: Vector2 = Vector2(16, -16)
## If true, centers the progress bar directly on the mouse cursor instead of using offset.
@export var center_progress_bar_on_mouse: bool = false

var _parent_2d: Node2D = null
var _grid_body: GridBody = null
var _grid_world: GridWorld = null

var _is_holding: bool = false
var _hold_time: float = 0.0
var _press_start_pos: Vector2 = Vector2.ZERO

var _is_dragging: bool = false
var _drag_offset: Vector2 = Vector2.ZERO
var _original_position: Vector2 = Vector2.ZERO
var _original_origin: Vector2i = Vector2i.ZERO
var _active_tween: Tween = null

## Optional Callable(target_cell: Vector2i) -> bool to validate drop placement.
var drop_validator: Callable


func _ready() -> void:
	add_to_group("draggable_bodies")
	_parent_2d = get_parent() as Node2D
	_resolve_references()
	if progress_bar:
		progress_bar.min_value = 0.0
		progress_bar.max_value = 100.0
		progress_bar.value = 0.0
		progress_bar.visible = false
		if progress_bar is Control:
			var ctrl := progress_bar as Control
			ctrl.mouse_filter = Control.MOUSE_FILTER_IGNORE
			ctrl.top_level = true


func _exit_tree() -> void:
	if _active_body == self:
		_active_body = null


func _process(delta: float) -> void:
	if _is_holding:
		_process_hold(delta)
	elif _is_dragging:
		_process_drag()


func _unhandled_input(event: InputEvent) -> void:
	if not enabled or not _parent_2d:
		return

	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				if (_active_body == null or _active_body == self) and _is_mouse_over() and not _is_dragging and not _has_higher_z_draggable_under_mouse():
					_start_hold()
					var vp := get_viewport()
					if vp:
						vp.set_input_as_handled()
			else:
				if _is_holding:
					_cancel_hold()
				elif _is_dragging:
					_finish_drag()
		elif mb.button_index == MOUSE_BUTTON_RIGHT and mb.pressed:
			if _is_holding:
				_cancel_hold()
			elif _is_dragging:
				_cancel_drag()

	elif event.is_action_pressed("ui_cancel"):
		if _is_holding:
			_cancel_hold()
		elif _is_dragging:
			_cancel_drag()


# ---------------------------------------------------------------------------
# Hold Logic & Progress Bar (Tooltip Style on Mouse)
# ---------------------------------------------------------------------------

# Callers: DraggableBody._unhandled_input (core/terminal/draggable_body.gd).
# Behavior & Mutations: Enters hold state and resets progress_bar without showing it until progress_bar_delay elapses.
func _start_hold() -> void:
	if _active_tween and _active_tween.is_valid():
		_active_tween.kill()

	_active_body = self
	_is_holding = true
	_hold_time = 0.0
	_press_start_pos = _parent_2d.get_global_mouse_position()

	if progress_bar:
		progress_bar.value = 0.0
		_update_progress_bar_position()
		progress_bar.visible = progress_bar_delay <= 0.0
	hold_started.emit()


# Callers: DraggableBody._process (core/terminal/draggable_body.gd).
# Behavior & Mutations: Advances hold timer, cancels on release or mouse drift, reveals progress_bar only after progress_bar_delay, and starts drag at hold_timer.
func _process_hold(delta: float) -> void:
	if not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		_cancel_hold()
		return

	var cur_pos := _parent_2d.get_global_mouse_position()
	# Cancel if mouse drifts away while holding
	if cur_pos.distance_to(_press_start_pos) > 16.0:
		_cancel_hold()
		return

	_hold_time += delta

	if progress_bar:
		var delay := minf(progress_bar_delay, maxf(hold_timer - 0.01, 0.0))
		if _hold_time >= delay:
			var progress := clampf(((_hold_time - delay) / maxf(hold_timer - delay, 0.001)) * 100.0, 0.0, 100.0)
			progress_bar.value = progress
			_update_progress_bar_position()
			progress_bar.visible = true
		else:
			progress_bar.visible = false

	if _hold_time >= hold_timer:
		_start_drag()


func _cancel_hold() -> void:
	_is_holding = false
	_hold_time = 0.0
	if _active_body == self:
		_active_body = null
	if progress_bar:
		progress_bar.visible = false
		progress_bar.value = 0.0
	hold_cancelled.emit()


func _update_progress_bar_position() -> void:
	if not progress_bar or not _parent_2d:
		return
	var mouse_pos := _parent_2d.get_global_mouse_position()
	var offset := progress_bar_offset
	if center_progress_bar_on_mouse and progress_bar is Control:
		offset = -(progress_bar as Control).size * 0.5
	if progress_bar is Control:
		(progress_bar as Control).global_position = mouse_pos + offset
		(progress_bar as Control).z_index = 100


# ---------------------------------------------------------------------------
# Dragging & Grid Snapping
# ---------------------------------------------------------------------------

# Callers: BuildController._on_card_pressed (core/inventory/build_controller.gd).
# Behavior & Mutations: Immediately begins dragging _parent_2d under the mouse cursor without a hold delay; sets _active_body, _parent_2d.global_position, and drag state.
func begin_drag() -> void:
	if not enabled:
		return
	if not _parent_2d:
		_parent_2d = get_parent() as Node2D
	if not _parent_2d:
		return
	if not _grid_body:
		_resolve_references()
	if _active_tween and _active_tween.is_valid():
		_active_tween.kill()

	_active_body = self
	_parent_2d.global_position = _parent_2d.get_global_mouse_position()
	_start_drag()


func _start_drag() -> void:
	_is_holding = false
	_is_dragging = true

	if progress_bar:
		progress_bar.visible = false

	_original_position = _parent_2d.global_position
	if _grid_body:
		_original_origin = _grid_body.grid_origin

	_drag_offset = _parent_2d.global_position - _parent_2d.get_global_mouse_position()
	drag_started.emit()


# Callers: DraggableBody._process (core/terminal/draggable_body.gd).
# Behavior & Mutations: Polls left mouse release (needed when a UI Control received the press) and moves _parent_2d to follow the cursor.
func _process_drag() -> void:
	if not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		_finish_drag()
		return
	_parent_2d.global_position = _parent_2d.get_global_mouse_position() + _drag_offset


func _finish_drag() -> void:
	_is_dragging = false
	if _active_body == self:
		_active_body = null

	var world := _get_world()
	if world and _grid_body:
		var cs := float(_grid_body.cell_size)
		var top_left := _parent_2d.global_position - Vector2(_grid_body.cell_x_amount, _grid_body.cell_y_amount) * cs * 0.5
		var target_cell := world.world_to_grid(top_left + Vector2(cs, cs) * 0.5)

		if drop_validator.is_valid() and not drop_validator.call(target_cell):
			_revert_drag()
			drag_ended.emit(false)
			return

		if not occupy_grid_on_drop or _grid_body.occupy_at(target_cell):
			var target_pos := world.grid_to_world_center(target_cell, _grid_body.cell_x_amount, _grid_body.cell_y_amount)
			_animate_to(target_pos, snap_duration)
			drag_ended.emit(true)
			return

	# Revert smoothly to original position if placement failed
	_revert_drag()
	drag_ended.emit(false)


func _cancel_drag() -> void:
	_is_dragging = false
	if _active_body == self:
		_active_body = null
	_revert_drag()
	drag_ended.emit(false)


func _revert_drag() -> void:
	if _grid_body and _grid_body.placed:
		_grid_body.occupy_at(_original_origin)
	_animate_to(_original_position, return_duration)


func _animate_to(target_pos: Vector2, duration: float) -> void:
	if not _parent_2d:
		return
	if _active_tween and _active_tween.is_valid():
		_active_tween.kill()
	_active_tween = _parent_2d.create_tween()
	_active_tween.tween_property(_parent_2d, "global_position", target_pos, duration) \
		.set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)


# ---------------------------------------------------------------------------
# Helpers
# ---------------------------------------------------------------------------

func _resolve_references() -> void:
	if not _parent_2d:
		return

	_grid_body = _parent_2d.get_node_or_null("GridBody") as GridBody
	if not _grid_body:
		for child in _parent_2d.get_children():
			if child is GridBody:
				_grid_body = child
				break

	if not progress_bar:
		progress_bar = _parent_2d.get_node_or_null("ProgressBar") as Range
		if not progress_bar:
			progress_bar = _parent_2d.get_node_or_null("TextureProgressBar") as Range


func _get_world() -> GridWorld:
	if _grid_body and _grid_body.grid_world:
		return _grid_body.grid_world
	if not _grid_world:
		_grid_world = get_tree().get_first_node_in_group("grid_world") as GridWorld
	return _grid_world


func _is_mouse_over() -> bool:
	if not _parent_2d:
		return false
	var mouse_pos := _parent_2d.get_global_mouse_position()
	var visual := _parent_2d.get_node_or_null("Visual") as Control
	if visual:
		return visual.get_global_rect().has_point(mouse_pos)

	var w := float((_grid_body.cell_x_amount if _grid_body else 1) * (_grid_body.cell_size if _grid_body else 32))
	var h := float((_grid_body.cell_y_amount if _grid_body else 1) * (_grid_body.cell_size if _grid_body else 32))
	var sprite := _parent_2d.get_node_or_null("Sprite2D") as Sprite2D
	if sprite and not sprite.centered:
		return Rect2(_parent_2d.global_position, Vector2(w, h)).has_point(mouse_pos)
	return Rect2(_parent_2d.global_position - Vector2(w, h) * 0.5, Vector2(w, h)).has_point(mouse_pos)


func _has_higher_z_draggable_under_mouse() -> bool:
	if not is_inside_tree() or not _parent_2d:
		return false
	for node in get_tree().get_nodes_in_group("draggable_bodies"):
		var other := node as DraggableBody
		if other and other != self and other.enabled and other._parent_2d:
			if other._parent_2d.z_index > _parent_2d.z_index and other._is_mouse_over():
				return true
	return false
