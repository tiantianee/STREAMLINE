extends EntityComponent
class_name InputSource
## Strategy interface for movement-facing input. Concrete sources (player, AI, replay)
## emit the same signals so movement components stay decoupled from input origin.


signal move_input_changed(direction: Vector2)
signal jump_pressed
signal jump_released

var move_input: Vector2 = Vector2.ZERO
var jump_held: bool = false


func _set_move_input(direction: Vector2) -> void:
	if direction == move_input:
		return
	move_input = direction
	move_input_changed.emit(direction)


func _set_jump_held(held: bool) -> void:
	if held == jump_held:
		return
	jump_held = held
	if held:
		jump_pressed.emit()
	else:
		jump_released.emit()
