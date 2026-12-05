class_name FreeCam extends Camera2D
## Free-roaming 2D camera with smooth WASD acceleration/deceleration and capped mouse-wheel zoom.

@export_group("Movement")
@export var move_speed: float = 500.0
@export var acceleration: float = 2800.0
@export var deceleration: float = 2400.0
## Scales pan speed inversely with zoom so screen-space panning feels consistent.
@export var scale_speed_with_zoom: bool = true
## Centers at the viewport midpoint on ready if left at Vector2.ZERO.
@export var center_on_viewport_if_zero: bool = true

@export_group("Zoom")
@export var min_zoom: float = 0.5
@export var max_zoom: float = 2.5
@export var zoom_step: float = 0.15
@export var zoom_smoothing: float = 12.0

var _velocity: Vector2 = Vector2.ZERO
var _target_zoom: float = 1.0


# Callers: Godot Engine (on node ready).
# Behavior & Mutations: Initializes _target_zoom from current zoom (clamped) and centers camera on viewport if at Vector2.ZERO.
func _ready() -> void:
	var lo := minf(min_zoom, max_zoom)
	var hi := maxf(min_zoom, max_zoom)
	_target_zoom = clampf(zoom.x, lo, hi)
	zoom = Vector2.ONE * _target_zoom

	if center_on_viewport_if_zero and position == Vector2.ZERO:
		var vp := get_viewport()
		if vp:
			position = vp.get_visible_rect().size * 0.5


# Callers: Godot Engine (every frame).
# Behavior & Mutations: Smoothly accelerates/decelerates _velocity toward WASD input, updates position, interpolates zoom, and syncs camera scroll.
func _process(delta: float) -> void:
	_update_movement(delta)
	_update_zoom(delta)
	force_update_scroll()


# Callers: Godot Engine (unhandled input events).
# Behavior & Mutations: Adjusts _target_zoom on mouse wheel up/down within [min_zoom, max_zoom].
func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if not mb.pressed:
			return
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP:
			_apply_zoom_factor(1.0 + zoom_step)
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_apply_zoom_factor(1.0 / maxf(1.0 + zoom_step, 0.01))


# Callers: FreeCam._process (scenes/world/free_cam.gd).
# Behavior & Mutations: Reads movement input, applies acceleration or deceleration to _velocity, and moves position.
func _update_movement(delta: float) -> void:
	var input_dir := _get_move_input()
	var zoom_scale := (1.0 / maxf(zoom.x, 0.01)) if scale_speed_with_zoom else 1.0
	var target_vel := input_dir * move_speed * zoom_scale
	var rate := (acceleration if input_dir != Vector2.ZERO else deceleration) * zoom_scale
	_velocity = _velocity.move_toward(target_vel, rate * delta)
	position += _velocity * delta


# Callers: FreeCam._process (scenes/world/free_cam.gd).
# Behavior & Mutations: Smoothly interpolates zoom toward Vector2.ONE * _target_zoom and snaps cleanly within threshold.
func _update_zoom(delta: float) -> void:
	var desired := Vector2.ONE * _target_zoom
	if absf(zoom.x - _target_zoom) < 0.001:
		zoom = desired
		return
	var weight := 1.0 - exp(-zoom_smoothing * delta)
	zoom = zoom.lerp(desired, weight)


# Callers: FreeCam._unhandled_input (scenes/world/free_cam.gd).
# Behavior & Mutations: Multiplies _target_zoom by factor and clamps it between min_zoom and max_zoom.
func _apply_zoom_factor(factor: float) -> void:
	var lo := minf(min_zoom, max_zoom)
	var hi := maxf(min_zoom, max_zoom)
	_target_zoom = clampf(_target_zoom * factor, lo, hi)


# Callers: FreeCam._update_movement (scenes/world/free_cam.gd).
# Behavior & Mutations: Returns normalized movement vector from InputMap actions or WASD keys; no state mutations.
func _get_move_input() -> Vector2:
	if InputMap.has_action("move_left") and InputMap.has_action("move_right") \
			and InputMap.has_action("move_up") and InputMap.has_action("move_down"):
		return Input.get_vector("move_left", "move_right", "move_up", "move_down")
	var x := float(Input.is_key_pressed(KEY_D)) - float(Input.is_key_pressed(KEY_A))
	var y := float(Input.is_key_pressed(KEY_S)) - float(Input.is_key_pressed(KEY_W))
	return Vector2(x, y).normalized()
