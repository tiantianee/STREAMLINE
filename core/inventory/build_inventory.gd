class_name BuildInventory extends Node
## Runtime inventory storing non-stackable rolled Terminals and stackable Hotbar items (turret, wire, lever).

@export var items: Array[Resource] = []
@export var default_terminal_scene: PackedScene = preload("res://scenes/player/terminal.tscn")


# Callers: Godot Engine (on entering scene tree).
# Behavior & Mutations: Registers this node in the "build_inventory" group for discovery by UI and BuildController.
func _enter_tree() -> void:
	add_to_group("build_inventory")


# Callers: Godot Engine (on node ready).
# Behavior & Mutations: Normalizes initial Inspector items (rolling seeds/layouts for Terminals) and emits SignalBus.inventory_changed.
func _ready() -> void:
	add_to_group("build_inventory")
	_normalize_initial_items()
	SignalBus.inventory_changed.emit()


# Callers: External systems (shop, rewards, debug scripts, InventoryUI).
# Behavior & Mutations: Prepares item (rolling an independent Terminal instance if applicable), appends to items, and emits SignalBus.inventory_changed.
func add_item(item: Resource) -> void:
	var prepared := _prepare_entry(item)
	if prepared == null:
		return
	items.append(prepared)
	SignalBus.inventory_changed.emit()


# Callers: BuildController._on_spawn_drag_ended (core/inventory/build_controller.gd).
# Behavior & Mutations: Removes the first matching entry from items and emits SignalBus.inventory_changed; returns true if removed.
func remove_item(item: Resource) -> bool:
	var idx := _find_item_index(item)
	if idx == -1:
		return false
	items.remove_at(idx)
	SignalBus.inventory_changed.emit()
	return true


# Callers: BuildController._on_card_pressed (core/inventory/build_controller.gd).
# Behavior & Mutations: Returns whether at least one matching item exists in items; no state mutations.
func has_item(item: Resource) -> bool:
	return _find_item_index(item) != -1


# Callers: InventoryUI._refresh_cards (scenes/ui/inventory/inventory.gd).
# Behavior & Mutations: Counts how many entries in items match item (always 1 for non-stackable Terminals); no state mutations.
func get_item_count(item: Resource) -> int:
	if item == null:
		return 0
	if not _is_entry_stackable(item):
		return 1 if has_item(item) else 0
	var count := 0
	for entry in items:
		if _items_match(entry, item):
			count += 1
	return count


# Callers: InventoryUI._refresh_cards (scenes/ui/inventory/inventory.gd).
# Behavior & Mutations: Returns all Terminal entries unstacked in insertion order; no state mutations.
func get_terminal_items() -> Array[Resource]:
	var result: Array[Resource] = []
	for entry in items:
		if entry != null and _is_entry_terminal(entry):
			result.append(entry)
	return result


# Callers: InventoryUI._refresh_cards (scenes/ui/inventory/inventory.gd).
# Behavior & Mutations: Returns unique non-Terminal (hotbar) entries in insertion order; no state mutations.
func get_hotbar_items() -> Array[Resource]:
	var result: Array[Resource] = []
	for entry in items:
		if entry == null or _is_entry_terminal(entry):
			continue
		var already_added := false
		for existing in result:
			if _items_match(existing, entry):
				already_added = true
				break
		if not already_added:
			result.append(entry)
	return result


# Callers: BuildInventory._ready (core/inventory/build_inventory.gd).
# Behavior & Mutations: Replaces Inspector-assigned Terminal entries with independent rolled runtime InventoryItem copies.
func _normalize_initial_items() -> void:
	for i in range(items.size()):
		if items[i] != null and _is_entry_terminal(items[i]):
			items[i] = _prepare_entry(items[i])


# Callers: BuildInventory.add_item, BuildInventory._normalize_initial_items (core/inventory/build_inventory.gd).
# Behavior & Mutations: Wraps TerminalData or duplicates Terminal InventoryItem with its own rolled seed and TerminalLayout.
func _prepare_entry(item: Resource) -> Resource:
	if item == null:
		return null
	if item is TerminalData:
		var tdata := item as TerminalData
		var wrapped := InventoryItem.new()
		wrapped.id = tdata.id
		wrapped.display_name = String(tdata.id) if tdata.id != &"" else "Terminal"
		wrapped.category = InventoryItem.Category.TERMINAL
		wrapped.stackable = false
		wrapped.icon = tdata.texture
		wrapped.scene = default_terminal_scene
		wrapped.terminal_data = tdata
		wrapped.ensure_rolled_layout()
		return wrapped
	if item is InventoryItem:
		var inv_item := item as InventoryItem
		if inv_item.is_terminal():
			var rolled := inv_item.duplicate() as InventoryItem
			rolled.category = InventoryItem.Category.TERMINAL
			rolled.stackable = false
			rolled.terminal_layout = null
			rolled.ensure_rolled_layout()
			return rolled
	return item


# Callers: BuildInventory.remove_item, BuildInventory.has_item (core/inventory/build_inventory.gd).
# Behavior & Mutations: Finds the first index in items matching item; no state mutations.
func _find_item_index(item: Resource) -> int:
	if item == null:
		return -1
	for i in range(items.size()):
		if _items_match(items[i], item):
			return i
	return -1


# Callers: BuildInventory.get_item_count, BuildInventory.get_hotbar_items, BuildInventory._find_item_index.
# Behavior & Mutations: Compares two entries; non-stackable items match by exact reference only, stackables also match by id.
func _items_match(a: Resource, b: Resource) -> bool:
	if a == b:
		return true
	if a == null or b == null:
		return false
	if not _is_entry_stackable(a) or not _is_entry_stackable(b):
		return false
	var id_a = a.get("id")
	var id_b = b.get("id")
	if id_a is StringName and id_b is StringName and id_a != &"" and id_a == id_b:
		return true
	return false


# Callers: BuildInventory.get_terminal_items, BuildInventory.get_hotbar_items, BuildInventory._normalize_initial_items.
# Behavior & Mutations: Returns true if entry represents a Terminal; no state mutations.
func _is_entry_terminal(entry: Resource) -> bool:
	if entry is InventoryItem:
		return (entry as InventoryItem).is_terminal()
	return entry is TerminalData


# Callers: BuildInventory.get_item_count, BuildInventory._items_match.
# Behavior & Mutations: Returns true if entry is allowed to stack; no state mutations.
func _is_entry_stackable(entry: Resource) -> bool:
	if entry is InventoryItem:
		return (entry as InventoryItem).is_stackable()
	if entry is TerminalData:
		return false
	return true
