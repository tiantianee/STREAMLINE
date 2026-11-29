extends CharacterBody2D
class_name EntityOrchestrator
## Lightweight lifecycle coordinator for composed entity components.
## Extend this to wire entity-specific behavior; keep gameplay logic in components.


signal entity_ready

@export_group("Scene Nodes")
@export var components_path: NodePath = ^"Components"
@export var sprite_path: NodePath = ^"SpriteNode/Sprite2D"
@export var animation_tree_path: NodePath = ^"AnimationTree"
@export var animation_player_path: NodePath = ^"AnimationTree/AnimationPlayer"
@export var hitbox_path: NodePath = ^"Hitbox"
@export var hurtbox_path: NodePath = ^"HurtBox"

var components: Node
var sprite: Sprite2D
var animation_tree: AnimationTree
var animation_player: AnimationPlayer
var hitbox: Area2D
var hurtbox: Area2D

var _component_cache: Dictionary = {}


func _ready() -> void:
	_resolve_scene_nodes()
	_configure_entity()
	call_deferred("_finalize_entity_setup")


func _finalize_entity_setup() -> void:
	_discover_components()
	_bind_entity()
	entity_ready.emit()
	_on_entity_ready()


func get_component(type: Variant) -> EntityComponent:
	var cache_key := _component_cache_key(type)
	if _component_cache.has(cache_key):
		return _component_cache[cache_key] as EntityComponent
	var found := _find_component(type)
	if found != null:
		_component_cache[cache_key] = found
	return found


func get_components(type: Variant) -> Array[EntityComponent]:
	var matches: Array[EntityComponent] = []
	if components == null:
		return matches
	for child in components.get_children():
		if child is EntityComponent and is_instance_of(child, type):
			matches.append(child as EntityComponent)
	return matches


func has_component(type: Variant) -> bool:
	return get_component(type) != null


func _resolve_scene_nodes() -> void:
	components = get_node_or_null(components_path)
	sprite = get_node_or_null(sprite_path) as Sprite2D
	animation_tree = get_node_or_null(animation_tree_path) as AnimationTree
	animation_player = get_node_or_null(animation_player_path) as AnimationPlayer
	hitbox = get_node_or_null(hitbox_path) as Area2D
	hurtbox = get_node_or_null(hurtbox_path) as Area2D


func _discover_components() -> void:
	_component_cache.clear()
	if components == null:
		push_warning("%s: Components node not found at %s" % [name, components_path])
		return
	for child in components.get_children():
		if child is EntityComponent:
			var cache_key := _component_cache_key_from_node(child)
			if not _component_cache.has(cache_key):
				_component_cache[cache_key] = child


func _find_component(type: Variant) -> EntityComponent:
	if components == null:
		return null
	for child in components.get_children():
		if child is EntityComponent and is_instance_of(child, type):
			return child as EntityComponent
	return null


func _component_cache_key_from_node(component: Node) -> String:
	var script := component.get_script() as Script
	if script != null and not script.get_global_name().is_empty():
		return script.get_global_name()
	return component.get_class()


func _component_cache_key(type: Variant) -> String:
	if typeof(type) == TYPE_STRING:
		return type
	if typeof(type) == TYPE_STRING_NAME:
		return String(type)
	if type is Script:
		var script := type as Script
		if not script.get_global_name().is_empty():
			return script.get_global_name()
		return script.resource_path.get_file().get_basename()
	return str(type)


func _configure_entity() -> void:
	pass


func _bind_entity() -> void:
	pass


func _on_entity_ready() -> void:
	pass
