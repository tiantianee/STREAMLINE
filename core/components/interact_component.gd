class_name InteractComponent extends Node
## Generic interaction trigger component.
## Listens for any InputMap action (e.g. "LEFT_CLICK", "JUMP", "interact")
## and calls start_interaction() on the assigned target_component.

## InputMap action name from Project Settings -> Input Map.
@export var input_action: StringName = &""

## The sibling/target component whose start_interaction() method will be called.
## Note: Every interactable target component must implement start_interaction().
@export var target_component: Node


func _ready() -> void:
	pass


func _unhandled_input(event: InputEvent) -> void:
	if input_action == &"":
		return
	if not event.is_action_pressed(input_action):
		return

	# For mouse button actions, only trigger if the cursor is over the parent's Visual rect.
	if event is InputEventMouseButton:
		var parent := get_parent()
		if parent and parent.has_node("Visual"):
			var visual := parent.get_node("Visual") as Control
			if visual and not visual.get_global_rect().has_point(visual.get_global_mouse_position()):
				return

	_trigger_interaction()


func _trigger_interaction() -> void:
	if target_component and target_component.has_method("start_interaction"):
		target_component.start_interaction()
