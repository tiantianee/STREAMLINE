class_name PowerNode extends Node
## Stores the port layout and exposes port queries. No physics or signals.

var _layout: TerminalLayout = null

func setup(layout: TerminalLayout) -> void:
	_layout = layout

func has_port(cell: Vector2i, dir: Vector2i) -> bool:
	if _layout == null:
		return false
	return _layout.has_port(cell, dir)

func get_ports() -> Array[Dictionary]:
	if _layout == null:
		return []
	return _layout.get_ports()
