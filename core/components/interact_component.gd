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


# Callers: Godot Engine (unhandled input events).
# Behavior & Mutations: Triggers target_component.start_interaction() when input_action is pressed (and cursor is over parent for mouse clicks).
func _unhandled_input(event: InputEvent) -> void:
	if input_action == &"":
		return
	if not event.is_action_pressed(input_action):
		return

	# For mouse button actions, only trigger if the cursor is over the parent's visual/footprint.
	if event is InputEventMouseButton:
		if not _is_mouse_over_parent(get_parent()):
			return

	_trigger_interaction()


# Callers: InteractComponent._unhandled_input (core/components/interact_component.gd).
# Behavior & Mutations: Checks Control, Sprite2D, Mount Sprite2D, or GridBody bounds under the cursor; no state mutations.
func _is_mouse_over_parent(parent: Node) -> bool:
	if not parent:
		return false

	var visual := parent.get_node_or_null("Visual")
	if visual is Control:
		var ctrl := visual as Control
		return ctrl.get_global_rect().has_point(ctrl.get_global_mouse_position())
	if visual is Sprite2D:
		var spr := visual as Sprite2D
		if spr.get_rect().has_point(spr.to_local(spr.get_global_mouse_position())):
			return true
		var mount := parent.get_node_or_null("Mount") as Sprite2D
		if mount and mount.get_rect().has_point(mount.to_local(mount.get_global_mouse_position())):
			return true
		return false

	if parent is Node2D:
		var p2d := parent as Node2D
		var gb := parent.get_node_or_null("GridBody") as GridBody
		var w := float((gb.cell_x_amount if gb else 1) * (gb.cell_size if gb else 32))
		var h := float((gb.cell_y_amount if gb else 1) * (gb.cell_size if gb else 32))
		var local_mouse := p2d.to_local(p2d.get_global_mouse_position())
		return Rect2(-Vector2(w, h) * 0.5, Vector2(w, h)).has_point(local_mouse)

	return false


func _trigger_interaction() -> void:
	if target_component and target_component.has_method("start_interaction"):
		target_component.start_interaction()
