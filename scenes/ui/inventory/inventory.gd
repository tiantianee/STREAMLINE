class_name InventoryUI extends Control
## Tray UI displaying non-stackable randomized Terminal cards in CardContainer
## and stackable hotbar items (turret, wire, lever) in Hotbar.

@export var card_scene: PackedScene = preload("res://scenes/ui/inventory/inventory_card.tscn")
@export var inventory: BuildInventory
## Optional fallback items used only when no BuildInventory exists in the scene.
@export var starting_items: Array[Resource] = []

@onready var card_container: HBoxContainer = get_node_or_null("%CardContainer")
@onready var hotbar_container: HBoxContainer = get_node_or_null("%Hotbar")


# Callers: Godot Engine (on node ready).
# Behavior & Mutations: Resolves or creates BuildInventory, connects SignalBus.inventory_changed, and populates both trays.
func _ready() -> void:
	_resolve_inventory()
	if not SignalBus.inventory_changed.is_connected(_refresh_cards):
		SignalBus.inventory_changed.connect(_refresh_cards)
	_refresh_cards()


# Callers: Godot Engine (when node exits scene tree).
# Behavior & Mutations: Disconnects SignalBus.inventory_changed.
func _exit_tree() -> void:
	if SignalBus.inventory_changed.is_connected(_refresh_cards):
		SignalBus.inventory_changed.disconnect(_refresh_cards)


# Callers: External scripts swapping inventory source at runtime.
# Behavior & Mutations: Rebinds inventory reference and refreshes both trays.
func set_inventory(new_inventory: BuildInventory) -> void:
	inventory = new_inventory
	if is_node_ready():
		_refresh_cards()


# Callers: InventoryUI._ready (scenes/ui/inventory/inventory.gd).
# Behavior & Mutations: Finds BuildInventory via export or group, or creates a local fallback BuildInventory seeded with starting_items.
func _resolve_inventory() -> void:
	if not inventory and is_inside_tree():
		inventory = get_tree().get_first_node_in_group("build_inventory") as BuildInventory
	if not inventory:
		var local_inv := BuildInventory.new()
		local_inv.name = "LocalBuildInventory"
		local_inv.items = starting_items.duplicate()
		add_child(local_inv)
		inventory = local_inv


# Callers: InventoryUI._ready, InventoryUI.set_inventory, SignalBus.inventory_changed.
# Behavior & Mutations: Clears CardContainer and Hotbar, then spawns InventoryCard nodes for Terminals and stackable hotbar items.
func _refresh_cards() -> void:
	_clear_container(card_container)
	_clear_container(hotbar_container)

	if not inventory or not card_scene:
		return

	# Right dock (CardContainer): Terminals + Power infrastructure (wires, levers).
	if card_container:
		for item in inventory.get_terminal_items():
			_spawn_card(card_container, item, 1)

	for item in inventory.get_hotbar_items():
		var count := inventory.get_item_count(item)
		if _is_infra_item(item):
			if card_container:
				_spawn_card(card_container, item, count)
		else:
			if hotbar_container:
				_spawn_card(hotbar_container, item, count)


func _is_infra_item(item: Resource) -> bool:
	if item is InventoryItem:
		var inv_item := item as InventoryItem
		return inv_item.is_terminal() or inv_item.id == &"wire" or inv_item.id == &"lever"
	return item is TerminalData


# Callers: InventoryUI._refresh_cards (scenes/ui/inventory/inventory.gd).
# Behavior & Mutations: Removes and frees all children from container.
func _clear_container(container: Control) -> void:
	if not container:
		return
	for child in container.get_children():
		container.remove_child(child)
		child.queue_free()


# Callers: InventoryUI._refresh_cards (scenes/ui/inventory/inventory.gd).
# Behavior & Mutations: Instantiates card_scene, adds it to container, and assigns item and count.
func _spawn_card(container: Control, item: Resource, item_count: int) -> void:
	var card := card_scene.instantiate() as InventoryCard
	if not card:
		return
	container.add_child(card)
	card.set_item(item, item_count)
