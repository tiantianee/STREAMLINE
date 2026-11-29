extends MovementComponent
class_name PlatformerMovementComponent
## 2D platformer movement with coyote time and jump buffering.


@export var speed: float = 220.0
@export var jump_velocity: float = -420.0
@export var gravity: float = 980.0
@export var coyote_time: float = 0.12
@export var jump_buffer_time: float = 0.12
@export var allow_air_control: bool = true
@export_range(0.0, 1.0, 0.01) var air_control_multiplier: float = 0.85

var _coyote_timer: float = 0.0
var _jump_buffer_timer: float = 0.0


func _on_input_source_bound(source: InputSource) -> void:
	source.jump_pressed.connect(_on_jump_pressed)


func _physics_process(delta: float) -> void:
	var body := get_entity()
	if body == null:
		return

	if body.is_on_floor():
		_coyote_timer = coyote_time
	else:
		body.velocity.y += gravity * delta
		_coyote_timer = maxf(_coyote_timer - delta, 0.0)

	_jump_buffer_timer = maxf(_jump_buffer_timer - delta, 0.0)

	var horizontal := _move_input.x * speed
	if body.is_on_floor() or allow_air_control:
		var control := 1.0 if body.is_on_floor() else air_control_multiplier
		body.velocity.x = horizontal * control

	_try_consume_jump(body)
	body.move_and_slide()


func _on_jump_pressed() -> void:
	_jump_buffer_timer = jump_buffer_time


func _try_consume_jump(body: CharacterBody2D) -> void:
	if _jump_buffer_timer <= 0.0 or _coyote_timer <= 0.0:
		return
	body.velocity.y = jump_velocity
	_jump_buffer_timer = 0.0
	_coyote_timer = 0.0


func _exit_tree() -> void:
	if _input_source != null and _input_source.jump_pressed.is_connected(_on_jump_pressed):
		_input_source.jump_pressed.disconnect(_on_jump_pressed)
	super._exit_tree()
