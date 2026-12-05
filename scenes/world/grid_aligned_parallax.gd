class_name GridAlignedParallax extends Parallax2D
## Keeps Parallax2D's repeating background tiles aligned with GridWorld's cell origin.

@export var grid_world: GridWorld


# Callers: Godot Engine (on node ready).
# Behavior & Mutations: Resolves GridWorld, connects viewport resize and grid expansion, and schedules initial alignment.
func _ready() -> void:
	if not grid_world and is_inside_tree():
		grid_world = get_tree().get_first_node_in_group("grid_world") as GridWorld
	var vp := get_viewport()
	if vp and not vp.size_changed.is_connected(_on_viewport_resized):
		vp.size_changed.connect(_on_viewport_resized)
	if not SignalBus.grid_expanded.is_connected(_on_grid_expanded):
		SignalBus.grid_expanded.connect(_on_grid_expanded)
	call_deferred("align_to_grid")


# Callers: Godot Engine (when node exits scene tree).
# Behavior & Mutations: Disconnects viewport size_changed and SignalBus.grid_expanded.
func _exit_tree() -> void:
	var vp := get_viewport()
	if vp and vp.size_changed.is_connected(_on_viewport_resized):
		vp.size_changed.disconnect(_on_viewport_resized)
	if SignalBus.grid_expanded.is_connected(_on_grid_expanded):
		SignalBus.grid_expanded.disconnect(_on_grid_expanded)


# Callers: GridAlignedParallax._ready (deferred), Viewport.size_changed, SignalBus.grid_expanded.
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


# Callers: SignalBus.grid_expanded (_global/signal_bus.gd).
# Behavior & Mutations: Re-aligns background tile seams when GridWorld expands.
func _on_grid_expanded(_new_size: Vector2i) -> void:
	align_to_grid()
