extends Node
class_name EntityComponent
## Base for entity-attached components. Resolves the owning CharacterBody2D
## without requiring sibling awareness or a central coordinator.


signal component_enabled
signal component_disabled

@export var enabled: bool = true:
	get:
		return _enabled
	set(value):
		set_enabled(value)

var _entity: CharacterBody2D
var _enabled: bool = true
var _process_was_active: bool = false
var _physics_process_was_active: bool = false


func _ready() -> void:
	_entity = _resolve_entity()
	_enabled = enabled
	call_deferred("_apply_initial_enabled_state")


func get_entity() -> CharacterBody2D:
	return _entity


func is_enabled() -> bool:
	return _enabled


func set_enabled(value: bool) -> void:
	if _enabled == value:
		return

	if value:
		_enabled = true
		set_process(_process_was_active)
		set_physics_process(_physics_process_was_active)
		component_enabled.emit()
		_on_component_enabled()
	else:
		_process_was_active = is_processing()
		_physics_process_was_active = is_physics_processing()
		_enabled = false
		set_process(false)
		set_physics_process(false)
		component_disabled.emit()
		_on_component_disabled()


func _apply_initial_enabled_state() -> void:
	if not _enabled:
		set_enabled(false)


func _on_component_enabled() -> void:
	pass


func _on_component_disabled() -> void:
	pass


func _resolve_entity() -> CharacterBody2D:
	var node: Node = get_parent()
	while node:
		if node is CharacterBody2D:
			return node as CharacterBody2D
		node = node.get_parent()
	push_error("%s: Could not find CharacterBody2D ancestor." % name)
	return null
