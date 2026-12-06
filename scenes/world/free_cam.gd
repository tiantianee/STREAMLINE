class_name FreeCam extends Camera2D
## Free-roaming 2D camera with smooth WASD acceleration/deceleration, capped zoom
## constrained by camera limits, smooth edge clamping, and wave-based limit expansion.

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

@export_group("Wave Expansion")
@export var expand_on_wave: bool = true
@export var expand_every_n_waves: int = 5
@export var limit_expand_factor: float = 1.5

@export_group("Screen Shake")
## Peak shake offset, in pixels, when the main core is damaged.
@export var core_damage_shake: float = 4.0
## How quickly the shake decays, in pixels per second.
@export var shake_decay: float = 24.0

var _velocity: Vector2 = Vector2.ZERO
var _target_zoom: float = 1.0
var _shake_strength: float = 0.0


# Callers: Godot Engine (on node ready).
# Behavior & Mutations: Initializes clamped _target_zoom, centers camera if at ZERO, clamps position, and connects SignalBus.wave_ended.
func _ready() -> void:
	var lo := _get_effective_min_zoom()
	var hi := maxf(min_zoom, max_zoom)
	_target_zoom = clampf(zoom.x, lo, hi)
	zoom = Vector2.ONE * _target_zoom

	if center_on_viewport_if_zero and position == Vector2.ZERO:
		var vp := get_viewport()
		if vp:
			position = vp.get_visible_rect().size * 0.5

	_clamp_position_to_limits()

	if not SignalBus.wave_ended.is_connected(_on_wave_ended):
		SignalBus.wave_ended.connect(_on_wave_ended)
	if not SignalBus.core_damaged.is_connected(_on_core_damaged):
		SignalBus.core_damaged.connect(_on_core_damaged)


# Callers: Godot Engine (when node exits scene tree).
# Behavior & Mutations: Disconnects SignalBus.wave_ended and SignalBus.core_damaged.
func _exit_tree() -> void:
	if SignalBus.wave_ended.is_connected(_on_wave_ended):
		SignalBus.wave_ended.disconnect(_on_wave_ended)
	if SignalBus.core_damaged.is_connected(_on_core_damaged):
		SignalBus.core_damaged.disconnect(_on_core_damaged)


# Callers: Godot Engine (every frame).
# Behavior & Mutations: Smoothly moves camera, interpolates zoom within effective limits, clamps position cleanly to limits, applies shake, and syncs scroll.
func _process(delta: float) -> void:
	_update_movement(delta)
	_update_zoom(delta)
	_clamp_position_to_limits()
	_update_shake(delta)
	force_update_scroll()


# Callers: Godot Engine (unhandled input events).
# Behavior & Mutations: Adjusts _target_zoom on mouse wheel up/down within [effective_min_zoom, max_zoom].
func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if not mb.pressed:
			return
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP:
			_apply_zoom_factor(1.0 + zoom_step)
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_apply_zoom_factor(1.0 / maxf(1.0 + zoom_step, 0.01))


# Callers: FreeCam._on_wave_ended (scenes/world/free_cam.gd) or external systems.
# Behavior & Mutations: Expands finite camera limits around their center by factor.
func expand_limits(factor: float = 1.5) -> void:
	if not _has_finite_limits() or factor <= 0.0:
		return
	var center_x := (float(limit_left) + float(limit_right)) * 0.5
	var center_y := (float(limit_top) + float(limit_bottom)) * 0.5
	var half_w := (float(limit_right) - float(limit_left)) * 0.5 * factor
	var half_h := (float(limit_bottom) - float(limit_top)) * 0.5 * factor
	limit_left = roundi(center_x - half_w)
	limit_right = roundi(center_x + half_w)
	limit_top = roundi(center_y - half_h)
	limit_bottom = roundi(center_y + half_h)


# Callers: SignalBus.wave_ended (_global/signal_bus.gd).
# Behavior & Mutations: Expands camera limits by limit_expand_factor every expand_every_n_waves waves.
func _on_wave_ended(wave: int) -> void:
	if expand_on_wave and wave > 0 and expand_every_n_waves > 0 and wave % expand_every_n_waves == 0:
		expand_limits(limit_expand_factor)


# Callers: SignalBus.core_damaged (_global/signal_bus.gd).
# Behavior & Mutations: Kicks a slight screen shake whenever the main core is damaged.
func _on_core_damaged(_amount: int) -> void:
	add_shake(core_damage_shake)


# Callers: FreeCam._on_core_damaged (scenes/world/free_cam.gd) or external systems.
# Behavior & Mutations: Raises _shake_strength to at least strength.
func add_shake(strength: float) -> void:
	_shake_strength = maxf(_shake_strength, strength)


# Callers: FreeCam._process (scenes/world/free_cam.gd).
# Behavior & Mutations: Decays _shake_strength and applies a random camera offset.
func _update_shake(delta: float) -> void:
	if _shake_strength <= 0.0:
		if offset != Vector2.ZERO:
			offset = Vector2.ZERO
		return
	_shake_strength = move_toward(_shake_strength, 0.0, shake_decay * delta)
	offset = Vector2(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0)) * _shake_strength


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
# Behavior & Mutations: Smoothly interpolates zoom toward clamped _target_zoom and clamps zoom above effective_min_zoom.
func _update_zoom(delta: float) -> void:
	var lo := _get_effective_min_zoom()
	var hi := maxf(min_zoom, max_zoom)
	_target_zoom = clampf(_target_zoom, lo, hi)
	var desired := Vector2.ONE * _target_zoom
	if absf(zoom.x - _target_zoom) < 0.001:
		zoom = desired
		return
	var weight := 1.0 - exp(-zoom_smoothing * delta)
	var next_z := maxf(zoom.lerp(desired, weight).x, lo)
	zoom = Vector2.ONE * next_z


# Callers: FreeCam._unhandled_input (scenes/world/free_cam.gd).
# Behavior & Mutations: Multiplies _target_zoom by factor and clamps it between effective_min_zoom and max_zoom.
func _apply_zoom_factor(factor: float) -> void:
	var lo := _get_effective_min_zoom()
	var hi := maxf(min_zoom, max_zoom)
	_target_zoom = clampf(_target_zoom * factor, lo, hi)


# Callers: FreeCam._ready, FreeCam._process (scenes/world/free_cam.gd).
# Behavior & Mutations: Clamps position within the valid visible center box inside camera limits and clears outward _velocity so panning feels responsive.
func _clamp_position_to_limits() -> void:
	if not _has_finite_limits():
		return
	var vp := get_viewport()
	if not vp:
		return
	var vp_size := vp.get_visible_rect().size
	var cur_zoom := maxf(zoom.x, 0.001)
	var half_view := (vp_size * 0.5) / cur_zoom

	var min_x := float(limit_left) + half_view.x
	var max_x := float(limit_right) - half_view.x
	if min_x >= max_x:
		position.x = (float(limit_left) + float(limit_right)) * 0.5
		_velocity.x = 0.0
	elif position.x < min_x:
		position.x = min_x
		if _velocity.x < 0.0:
			_velocity.x = 0.0
	elif position.x > max_x:
		position.x = max_x
		if _velocity.x > 0.0:
			_velocity.x = 0.0

	var min_y := float(limit_top) + half_view.y
	var max_y := float(limit_bottom) - half_view.y
	if min_y >= max_y:
		position.y = (float(limit_top) + float(limit_bottom)) * 0.5
		_velocity.y = 0.0
	elif position.y < min_y:
		position.y = min_y
		if _velocity.y < 0.0:
			_velocity.y = 0.0
	elif position.y > max_y:
		position.y = max_y
		if _velocity.y > 0.0:
			_velocity.y = 0.0


# Callers: FreeCam._ready, FreeCam._update_zoom, FreeCam._apply_zoom_factor (scenes/world/free_cam.gd).
# Behavior & Mutations: Computes minimum zoom that fits viewport inside finite camera limits; no state mutations.
func _get_effective_min_zoom() -> float:
	var lo := minf(min_zoom, max_zoom)
	var hi := maxf(min_zoom, max_zoom)
	var vp := get_viewport()
	if vp and _has_finite_limits():
		var vp_size := vp.get_visible_rect().size
		var limit_w := maxf(float(limit_right - limit_left), 1.0)
		var limit_h := maxf(float(limit_bottom - limit_top), 1.0)
		lo = maxf(lo, maxf(vp_size.x / limit_w, vp_size.y / limit_h))
	return minf(lo, hi)


# Callers: FreeCam.expand_limits, FreeCam._clamp_position_to_limits, FreeCam._get_effective_min_zoom.
# Behavior & Mutations: Returns true if camera limits are bounded rather than Godot's default 10M sentinel values; no state mutations.
func _has_finite_limits() -> bool:
	return (limit_right - limit_left) < 1000000 and (limit_bottom - limit_top) < 1000000


# Callers: FreeCam._update_movement (scenes/world/free_cam.gd).
# Behavior & Mutations: Returns normalized movement vector from InputMap actions or WASD keys; no state mutations.
func _get_move_input() -> Vector2:
	if InputMap.has_action("move_left") and InputMap.has_action("move_right") \
			and InputMap.has_action("move_up") and InputMap.has_action("move_down"):
		return Input.get_vector("move_left", "move_right", "move_up", "move_down")
	var x := float(Input.is_key_pressed(KEY_D)) - float(Input.is_key_pressed(KEY_A))
	var y := float(Input.is_key_pressed(KEY_S)) - float(Input.is_key_pressed(KEY_W))
	return Vector2(x, y).normalized()
