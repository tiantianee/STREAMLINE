class_name PowerComponent
extends Node
## Base class for power components.
## Caches the owning entity's GridBody once so runtime solves never scan siblings again.


var grid_body: GridBody = null


# Callers: Godot Engine (on node ready).
# Behavior & Mutations: Resolves and caches the sibling GridBody; no other mutations.
func _ready() -> void:
	_resolve_grid_body()


# Callers: PowerComponent._ready, PowerComponent.get_grid_body (core/components/power/power_component.gd).
# Behavior & Mutations: Caches the sibling "GridBody" (direct lookup, then typed scan fallback).
func _resolve_grid_body() -> void:
	var parent := get_parent()
	if parent == null:
		return
	grid_body = parent.get_node_or_null("GridBody") as GridBody
	if grid_body != null:
		return
	for child in parent.get_children():
		if child is GridBody:
			grid_body = child as GridBody
			return


# Callers: PowerNetwork, Wire, Lever, Terminal and tooltip readouts.
# Behavior & Mutations: Returns the cached GridBody (may be null when detached); no state mutations.
func get_grid_body() -> GridBody:
	if grid_body == null and is_inside_tree():
		_resolve_grid_body()
	return grid_body
