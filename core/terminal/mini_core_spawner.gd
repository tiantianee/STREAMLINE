class_name MiniCoreSpawner extends Node
## Spawns mini cores inside PlayArea every N waves with wave-scaled health clamped to the main core.

@export var play_area: PlayArea
@export var grid_world: GridWorld
@export var main_core: Node
@export var mini_core_scene: PackedScene
@export var parent: Node
@export var every_n_waves: int = 5
@export var base_health: int = 10
@export var health_per_wave: int = 2
@export var max_share_of_main: float = 0.3


func _ready() -> void:
	if not grid_world:
		grid_world = get_tree().get_first_node_in_group("grid_world") as GridWorld
	if not main_core:
		main_core = get_tree().get_first_node_in_group("main_core")
	SignalBus.wave_ended.connect(_on_wave_ended)


func _exit_tree() -> void:
	if SignalBus.wave_ended.is_connected(_on_wave_ended):
		SignalBus.wave_ended.disconnect(_on_wave_ended)


func spawn(wave: int) -> Node:
	if not mini_core_scene or not play_area or not grid_world:
		push_warning("MiniCoreSpawner: Missing scene, play_area, or grid_world reference.")
		return null

	var instance: Node2D = mini_core_scene.instantiate() as Node2D
	if not instance:
		push_warning("MiniCoreSpawner: mini_core_scene must instantiate a Node2D.")
		return null

	var gb: GridBody = instance.get_node_or_null("GridBody") as GridBody
	var footprint: Vector2i = gb.grid_size if gb else Vector2i.ONE
	var cell: Vector2i = play_area.random_free_cell(footprint)
	if cell == Vector2i(-1, -1):
		push_warning("MiniCoreSpawner: No free cell in PlayArea for footprint %s." % footprint)
		instance.queue_free()
		return null

	var computed: int = base_health + health_per_wave * wave
	var mini_max: int = computed
	var main_max: float = _get_main_core_max_health()
	if main_max > 0.0:
		mini_max = mini(computed, int(main_max * max_share_of_main))
	mini_max = maxi(mini_max, 1)

	var target_parent: Node = parent if parent else get_parent()
	target_parent.add_child(instance)

	# Set max and current health before grid placement
	if instance.has_method("set_mini_health"):
		instance.call("set_mini_health", mini_max)
	else:
		var h: Health = instance.get_node_or_null("Health") as Health
		if h:
			h.setup(float(mini_max))

	if gb:
		gb.grid_world = grid_world
		if not gb.occupy_at(cell):
			push_warning("MiniCoreSpawner: Failed to occupy cell %s." % cell)
			instance.queue_free()
			return null

	instance.global_position = grid_world.grid_to_world_center(cell, footprint.x, footprint.y)
	return instance


func _on_wave_ended(wave: int) -> void:
	if wave > 0 and every_n_waves > 0 and wave % every_n_waves == 0:
		spawn(wave)


func _get_main_core_max_health() -> float:
	if not main_core:
		return 0.0
	var h: Health = main_core.get_node_or_null("Health") as Health
	return h.max_hp if h else 0.0
