extends MovementComponent
class_name GridBasedMovementComponent
## Retro grid-locked top-down movement. One tile per input, no mid-step redirection.


enum MoveState { IDLE, MOVING }

@export var tile_size: float = 16.0
@export var move_duration: float = 0.12
@export var snap_on_ready: bool = true

var _state: MoveState = MoveState.IDLE
var _queued_direction: Vector2 = Vector2.ZERO
var _move_tween: Tween


func _ready() -> void:
	super._ready()
	if snap_on_ready:
		_snap_entity_to_grid()


func _physics_process(_delta: float) -> void:
	if _state == MoveState.MOVING:
		return

	var direction := _move_input
	if direction.length_squared() == 0.0:
		direction = _queued_direction
	else:
		_queued_direction = _cardinalize(direction)

	if _queued_direction == Vector2.ZERO:
		return

	_start_step(_queued_direction)


func _start_step(direction: Vector2) -> void:
	var body := get_entity()
	if body == null:
		return

	var step := direction.normalized() * tile_size
	var target_position := body.global_position + step
	_state = MoveState.MOVING
	_queued_direction = Vector2.ZERO

	if _move_tween != null and _move_tween.is_valid():
		_move_tween.kill()

	_move_tween = create_tween()
	_move_tween.tween_property(body, "global_position", target_position, move_duration)\
		.set_trans(Tween.TRANS_LINEAR)\
		.set_ease(Tween.EASE_IN_OUT)
	_move_tween.finished.connect(_on_step_finished)


func _on_step_finished() -> void:
	_state = MoveState.IDLE
	_snap_entity_to_grid()


func _snap_entity_to_grid() -> void:
	var body := get_entity()
	if body == null or tile_size <= 0.0:
		return
	body.global_position = body.global_position.snapped(Vector2.ONE * tile_size)


func _cardinalize(direction: Vector2) -> Vector2:
	if direction.length_squared() == 0.0:
		return Vector2.ZERO
	if absf(direction.x) >= absf(direction.y):
		return Vector2(signf(direction.x), 0.0)
	return Vector2(0.0, signf(direction.y))


func _exit_tree() -> void:
	if _move_tween != null and _move_tween.is_valid():
		_move_tween.kill()
	super._exit_tree()
