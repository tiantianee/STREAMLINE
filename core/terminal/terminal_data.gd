class_name TerminalData extends Resource
## Static data template for a Terminal. Never holds runtime state.
## Instances are .tres files; layout is generated from seed at runtime.

@export var id: StringName

@export_group("Size Configuration")
## If false, uses fixed `size`. If true, randomly picks a size based on min/max or allowed_sizes.
@export var randomize_size: bool = false
@export var size := Vector2i.ONE
@export var min_size := Vector2i(1, 1)
@export var max_size := Vector2i(3, 3)
## Optional explicit pool of sizes to pick from (e.g. [1x1, 1x2, 2x2, 3x2]). If empty, uses min_size/max_size.
@export var allowed_sizes: Array[Vector2i] = []

@export_group("Attributes")
@export var rarity: int
@export var cost: int
@export var max_health: float
@export var texture: Texture2D
## NinePatch slice margin in pixels (art-dependent, set per texture).
@export var patch_margin: int = 8
## Minimum number of occupied sockets (1x1 always = 1).
@export var min_sockets: int = 1
