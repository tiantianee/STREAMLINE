class_name GridBody extends Node
## Passive data node: records the terminal's grid size and placed origin.
## Does NOT reference any GridWorld. Placement logic lives elsewhere.

@export var grid_size: Vector2i = Vector2i.ONE
@export var grid_origin: Vector2i = Vector2i.ZERO
var placed: bool = false
