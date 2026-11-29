class_name Socket extends Node2D
## Represents one socket cell inside a Terminal.
## Plugins are attached here at runtime; never pre-placed in the scene.

signal plugin_changed(new_plugin: Node)

var cell: Vector2i = Vector2i.ZERO
var plugin: Node = null

func is_empty() -> bool:
	return plugin == null

func set_plugin(new_plugin: Node) -> void:
	plugin = new_plugin
	plugin_changed.emit(plugin)
