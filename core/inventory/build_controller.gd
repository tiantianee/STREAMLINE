class_name BuildController extends Node
## Listens to SignalBus.card_pressed, spawns the world entity under the cursor,
## starts its DraggableBody drag, and commits or frees it on drag_ended.

@export var inventory: BuildInventory
@export var spawn_parent: Node
@export var default_terminal_scene: PackedScene = preload("res://scenes/player/terminal.tscn")

var _active_spawn: Node2D = null


# Callers: Godot Engine (on node ready).
# Behavior & Mutations: Resolves inventory fallback and connects SignalBus.card_pressed to _on_card_pressed.
func _ready() -> void:
	if not inventory and is_inside_tree():
		inventory = get_tree().get_first_node_in_group("build_inventory") as BuildInventory
	if not SignalBus.card_pressed.is_connected(_on_card_pressed):
		SignalBus.card_pressed.connect(_on_card_pressed)


# Callers: Godot Engine (when node exits scene tree).
# Behavior & Mutations: Disconnects SignalBus.card_pressed.
func _exit_tree() -> void:
	if SignalBus.card_pressed.is_connected(_on_card_pressed):
		SignalBus.card_pressed.disconnect(_on_card_pressed)


# Callers: SignalBus.card_pressed (_global/signal_bus.gd), emitted by InventoryCard._gui_input.
# Behavior & Mutations: Instantiates the item's world entity under the cursor, runs Terminal.setup() if applicable, connects drag_ended, and calls drag.begin_drag().
func _on_card_pressed(item: Resource) -> void:
	if item == null or is_instance_valid(_active_spawn):
		return
	if not inventory and is_inside_tree():
		inventory = get_tree().get_first_node_in_group("build_inventory") as BuildInventory
	if inventory and not inventory.has_item(item):
		return

	var spawn_spec := _resolve_spawn_spec(item)
	var scene_to_spawn: PackedScene = spawn_spec["scene"]
	var terminal_data: TerminalData = spawn_spec["terminal_data"]
	var terminal_seed: int = spawn_spec["terminal_seed"]
	if not scene_to_spawn:
		push_warning("BuildController: Could not resolve PackedScene for item '%s'." % item)
		return

	var entity := scene_to_spawn.instantiate() as Node2D
	if not entity:
		push_warning("BuildController: Spawned root for item '%s' is not a Node2D." % item)
		return

	var target_parent := _resolve_spawn_parent()
	if not target_parent:
		entity.queue_free()
		return

	target_parent.add_child(entity)

	var gb := entity.get_node_or_null("GridBody") as GridBody
	if gb:
		gb.snap_on_ready = false

	if terminal_data and entity.has_method("setup"):
		entity.call("setup", terminal_data, terminal_seed)

	var drag := _find_draggable_body(entity)
	if not drag:
		push_warning("BuildController: Spawned entity '%s' has no DraggableBody; freeing." % entity.name)
		entity.queue_free()
		return

	entity.global_position = entity.get_global_mouse_position()
	_active_spawn = entity
	drag.drag_ended.connect(_on_spawn_drag_ended.bind(entity, item), CONNECT_ONE_SHOT)
	drag.begin_drag()


# Callers: DraggableBody.drag_ended (core/terminal/draggable_body.gd).
# Behavior & Mutations: Clears _active_spawn; removes item from inventory on success or frees entity on failure.
func _on_spawn_drag_ended(success: bool, entity: Node2D, item: Resource) -> void:
	if _active_spawn == entity:
		_active_spawn = null

	if success:
		if inventory:
			inventory.remove_item(item)
	else:
		if is_instance_valid(entity):
			entity.queue_free()


# Callers: BuildController._on_card_pressed (core/inventory/build_controller.gd).
# Behavior & Mutations: Extracts PackedScene, optional TerminalData, and deterministic terminal_seed from item; no state mutations.
func _resolve_spawn_spec(item: Resource) -> Dictionary:
	if item is InventoryItem:
		var inv_item := item as InventoryItem
		if inv_item.terminal_data:
			inv_item.ensure_rolled_layout()
		return {
			"scene": inv_item.scene,
			"terminal_data": inv_item.terminal_data,
			"terminal_seed": inv_item.terminal_seed if inv_item.terminal_seed != 0 else (randi() | 1),
		}
	if item is TerminalData:
		return {
			"scene": default_terminal_scene,
			"terminal_data": item as TerminalData,
			"terminal_seed": randi() | 1,
		}
	if item is PackedScene:
		return {
			"scene": item as PackedScene,
			"terminal_data": null,
			"terminal_seed": 0,
		}
	return {"scene": null, "terminal_data": null, "terminal_seed": 0}


# Callers: BuildController._on_card_pressed (core/inventory/build_controller.gd).
# Behavior & Mutations: Finds the world Node parent where spawned entities should be added; no state mutations.
func _resolve_spawn_parent() -> Node:
	if spawn_parent and is_instance_valid(spawn_parent):
		return spawn_parent
	if not is_inside_tree():
		return null
	var current_scene := get_tree().current_scene
	if current_scene:
		var entity_container := current_scene.get_node_or_null("EntityContainer")
		if entity_container:
			return entity_container
		return current_scene
	return get_parent()


# Callers: BuildController._on_card_pressed (core/inventory/build_controller.gd).
# Behavior & Mutations: Locates a DraggableBody child on entity; no state mutations.
func _find_draggable_body(entity: Node) -> DraggableBody:
	var direct := entity.get_node_or_null("DraggableBody") as DraggableBody
	if direct:
		return direct
	for child in entity.get_children():
		if child is DraggableBody:
			return child as DraggableBody
	return null
