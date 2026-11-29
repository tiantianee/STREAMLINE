class_name TerminalData extends Resource
## Static data template for a Terminal. Never holds runtime state.
## Instances are .tres files; layout is generated from seed at runtime.

@export var id: StringName
@export var size := Vector2i.ONE
@export var rarity: int
@export var cost: int
@export var max_health: float
@export var texture: Texture2D
## NinePatch slice margin in pixels (art-dependent, set per texture).
@export var patch_margin: int = 8
## Minimum number of occupied sockets (1x1 always = 1).
@export var min_sockets: int = 1
## Minimum number of active perimeter ports (always >= 4).
@export var min_ports: int = 4
