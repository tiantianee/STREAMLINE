class_name UpgradeInventorySidebar extends PanelContainer
## Sidebar UI that displays all collected, unused upgrades from UpgradeInventory.

@export var inventory: UpgradeInventory
@export var slot_scene: PackedScene

@onready var _inventory_grid: GridContainer = get_node_or_null("%InventoryGrid")
@onready var _close_button: Button = get_node_or_null("%CloseButton")


## Caller: Godot, once when the sidebar enters the scene tree.
## Mutates: visible (hidden), connects _close_button.pressed and inventory.inventory_changed.
func _ready() -> void:
	visible = false
	if _close_button:
		_close_button.pressed.connect(close_sidebar)
	if inventory:
		inventory.inventory_changed.connect(_refresh_inventory)
	_refresh_inventory()


## Caller: HUD "Upgrade Inventory" button.
## Mutates: visible (toggles); emits SignalBus.upgrade_inventory_toggled.
func toggle_sidebar() -> void:
	set_open(not visible)


## Caller: toggle_sidebar() or _close_button.pressed.
## Mutates: visible; emits SignalBus.upgrade_inventory_toggled.
func set_open(is_open: bool) -> void:
	if visible == is_open:
		return
	visible = is_open
	if visible:
		_refresh_inventory()
	SignalBus.upgrade_inventory_toggled.emit(visible)


## Caller: _close_button.pressed.
## Mutates: visible (false) via set_open(false).
func close_sidebar() -> void:
	set_open(false)


## Caller: _ready(), set_open(), or UpgradeInventory.inventory_changed.
## Mutates: _inventory_grid children (rebuilds UpgradeSlot nodes).
func _refresh_inventory() -> void:
	if _inventory_grid == null:
		return
	for child in _inventory_grid.get_children():
		child.queue_free()

	if inventory == null or slot_scene == null:
		return

	for i in range(inventory.available_upgrades.size()):
		var slot: UpgradeSlot = slot_scene.instantiate()
		slot.is_equipment_slot = false
		_inventory_grid.add_child(slot)
		slot.set_upgrade(inventory.available_upgrades[i], i)
