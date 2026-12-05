class_name GridAlignedParallax extends Parallax2D
## Keeps Parallax2D's repeating background tiles aligned with GridWorld's cell origin.

@export var grid_world: GridWorld


# Callers: Godot Engine (on node ready).
# Behavior & Mutations: Resolves GridWorld, connects viewport resize, and schedules initial alignment.
func _ready() -> void:
	if not grid_world and is_inside_tree():
		grid_world = get_tree().get_first_node_in_group("grid_world") as GridWorld
	var vp := get_viewport()
	if vp and not vp.size_changed.is_connected(_on_viewport_resized):
		vp.size_changed.connect(_on_viewport_resized)
	call_deferred("align_to_grid")


# Callers: GridAlignedParallax._ready (deferred), Viewport.size_changed.
# Behavior & Mutations: Sets scroll_offset to GridWorld's cell (0,0) top-left so tile seams match grid lines.
func align_to_grid() -> void:
	if not grid_world and is_inside_tree():
		grid_world = get_tree().get_first_node_in_group("grid_world") as GridWorld
	if not grid_world:
		return
	scroll_offset = grid_world.grid_to_world_top_left(Vector2i.ZERO)


# Callers: Viewport.size_changed (scenes/world/grid_aligned_parallax.gd).
# Behavior & Mutations: Re-aligns after GridWorld re-centers on the resized viewport.
func _on_viewport_resized() -> void:
	call_deferred("align_to_grid")
