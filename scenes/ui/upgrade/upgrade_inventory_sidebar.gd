class_name UpgradeInventorySidebar extends PanelContainer
## Sidebar UI that displays all collected, unused upgrades from UpgradeInventory.
## Selecting a slot enables the Sell button, which sells that upgrade through UpgradeSellComponent.

@export var inventory: UpgradeInventory
@export var slot_scene: PackedScene
## Shop used as the price authority when selling an upgrade.
@export var shop: ShopUI

@onready var _inventory_grid: GridContainer = get_node_or_null("%InventoryGrid")
@onready var _close_button: Button = get_node_or_null("%CloseButton")
@onready var _sell_button: Button = get_node_or_null("%SellButton")
@onready var _sell_price_label: Label = get_node_or_null("%SellPriceLabel")
@onready var _sell_component: UpgradeSellComponent = get_node_or_null("%UpgradeSellComponent")

## Index of the selected upgrade in inventory.available_upgrades (-1 = none).
var _selected_index: int = -1


## Caller: Godot, once when the sidebar enters the scene tree.
## Mutates: visible (hidden); connects close/sell buttons, inventory_changed, and the sell component.
func _ready() -> void:
	visible = false
	if _close_button:
		_close_button.pressed.connect(close_sidebar)
	if _sell_button:
		_sell_button.pressed.connect(_on_sell_pressed)
	if _sell_component:
		_sell_component.inventory = inventory
		_sell_component.shop = shop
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
## Mutates: _inventory_grid children (rebuilds UpgradeSlot nodes), _selected_index (reset).
func _refresh_inventory() -> void:
	_selected_index = -1
	if _inventory_grid == null:
		_refresh_sell()
		return
	for child in _inventory_grid.get_children():
		child.queue_free()

	if inventory == null or slot_scene == null:
		_refresh_sell()
		return

	for i in range(inventory.available_upgrades.size()):
		var slot: UpgradeSlot = slot_scene.instantiate()
		slot.is_equipment_slot = false
		_inventory_grid.add_child(slot)
		slot.set_upgrade(inventory.available_upgrades[i], i)
		slot.slot_clicked.connect(_on_slot_clicked)
	_refresh_sell()


## Caller: UpgradeSlot.slot_clicked for every slot in the grid.
## Mutates: _selected_index; refreshes the sell button and price label.
func _on_slot_clicked(index: int, _upgrade: Resource) -> void:
	_selected_index = index
	_refresh_sell()


## Caller: _refresh_inventory(), _on_slot_clicked(), _on_sell_pressed().
## Mutates: _sell_button.disabled, _sell_price_label.text.
func _refresh_sell() -> void:
	if _sell_button == null or _sell_price_label == null:
		return
	var upgrade := _get_selected_upgrade()
	if _sell_component == null or not _sell_component.can_sell(upgrade):
		_sell_button.disabled = true
		_sell_price_label.text = "Select an upgrade"
		return
	_sell_button.disabled = false
	_sell_price_label.text = "Sell: $%.0f" % _sell_component.get_sell_price(upgrade)


## Caller: _refresh_sell().
## Mutates: nothing. Returns the selected upgrade, or null when the selection is stale.
func _get_selected_upgrade() -> Resource:
	if inventory == null or _selected_index < 0 or _selected_index >= inventory.available_upgrades.size():
		return null
	return inventory.available_upgrades[_selected_index]


## Caller: _sell_button.pressed.
## Mutates: inventory (via UpgradeSellComponent.sell); the resulting inventory_changed refreshes the UI.
func _on_sell_pressed() -> void:
	var upgrade := _get_selected_upgrade()
	if _sell_component == null or upgrade == null:
		return
	_sell_component.sell(upgrade)
