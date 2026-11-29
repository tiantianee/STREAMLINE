extends InputSource
class_name PlayerInputComponent
## Reads mapped player actions and publishes normalized input through InputSource signals.


@export var action_move_left: StringName = &"move_left"
@export var action_move_right: StringName = &"move_right"
@export var action_move_up: StringName = &"move_up"
@export var action_move_down: StringName = &"move_down"
@export var action_jump: StringName = &"jump"
@export var use_normalized_movement: bool = true


func _process(_delta: float) -> void:
	var direction := Input.get_vector(
		action_move_left,
		action_move_right,
		action_move_up,
		action_move_down
	)
	if use_normalized_movement and direction.length_squared() > 1.0:
		direction = direction.normalized()
	_set_move_input(direction)
	_set_jump_held(Input.is_action_pressed(action_jump))
