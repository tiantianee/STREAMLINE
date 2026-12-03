class_name ShopUI extends Control
## Main Shop UI combining ShopCatalog (left) and ShopInfoPanel (right).
## Call open_shop() to populate and show the shop.

@export_dir var shop_folder: String = "res://data/shop_items"
@export var currency_component: CurrencyComponent
@export var upgrade_inventory: UpgradeInventory

@onready var catalog: ShopCatalog = get_node_or_null("%ShopCatalog")
@onready var info_panel: ShopInfoPanel = get_node_or_null("%ShopInfoPanel")
@onready var balance_label: Label = get_node_or_null("%BalanceLabel")
@onready var close_button: Button = get_node_or_null("%CloseButton")

#All items from the directory
var _all_items: Array[PurchasableResource] = []

#Entry point when we are trying to use Interact System
func start_interaction():
	open_shop()
	

# Callers: Godot Engine (on node ready).
# Behavior & Mutations: Hides the shop, connects SignalBus shop signals and close_button.pressed.
func _ready() -> void:
	_all_items = _load_items(shop_folder)
	visible = false
	SignalBus.shop_item_selected.connect(_on_item_selected)
	SignalBus.shop_buy_requested.connect(_on_buy_requested)
	if close_button != null:
		close_button.pressed.connect(close_shop)

# Load the files in the directory into the Array
func _load_items(path: String) -> Array[PurchasableResource]:
	var result: Array[PurchasableResource] = []
	for file in DirAccess.get_files_at(path):
		file = file.trim_suffix(".remap")  # needed in exported builds
		if not file.ends_with(".tres"):
			continue
		var res := load(path.path_join(file)) as PurchasableResource
		if res != null:
			result.append(res.duplicate())  # fresh stock per game session
	return result
	
#Function for categorizing shop items between BASIC and NON BASIC.
func categorize_item(all_items, special_items: Array[PurchasableResource], basic_items: Array[PurchasableResource]):
	for item in all_items:
		item.restock()
		if item.category == PurchasableResource.Shopping_Category.BASIC:
			basic_items.append(item)
		else:
			special_items.append(item)
	
	return [special_items, basic_items]
	
# Callers: External game/wave/UI scripts.
# Behavior & Mutations: Shows the shop, populates catalog, clears info_panel, refreshes balance_label, and emits SignalBus.shop_opened.
func open_shop() -> void:
	print("catalog: ", catalog, " | info_panel: ", info_panel, " | balance_label: ", balance_label)
	
	var special_shop_items: Array[PurchasableResource]
	var basic_shop_items: Array[PurchasableResource]
	
	var shop_items = categorize_item(_all_items, special_shop_items, basic_shop_items)
	
	special_shop_items = shop_items[0]
	basic_shop_items = shop_items[1]
	
	visible = true
	catalog.populate(special_shop_items, basic_shop_items)
	info_panel.clear()
	_refresh_balance()
	SignalBus.shop_opened.emit()


# Callers: close_button.pressed (scenes/ui/shop/shop_ui.tscn) or external scripts.
# Behavior & Mutations: Hides the shop and emits SignalBus.shop_closed.
func close_shop() -> void:
	visible = false
	SignalBus.shop_closed.emit()


# Callers: ShopUI.open_shop, ShopUI._on_buy_requested (scenes/ui/shop/shop_ui.gd).
# Behavior & Mutations: Updates balance_label.text from currency_component.balance.
func _refresh_balance() -> void:
	if currency_component != null:
		balance_label.text = "Balance: %.0f" % currency_component.balance
	else:
		balance_label.text = "Balance: --"


# Callers: ShopUI._on_item_selected, ShopUI._on_buy_requested (scenes/ui/shop/shop_ui.gd).
# Behavior & Mutations: Returns whether currency_component.balance >= purchasable.price; no state mutations.
func _can_afford(purchasable: PurchasableResource) -> bool:
	if currency_component == null or purchasable == null:
		return false
	return currency_component.balance >= purchasable.price


# Callers: SignalBus.shop_item_selected (_global/signal_bus.gd).
# Behavior & Mutations: Calls info_panel.display_item with the selected purchasable and affordability.
func _on_item_selected(purchasable: PurchasableResource) -> void:
	info_panel.display_item(purchasable, _can_afford(purchasable))


# Callers: SignalBus.shop_buy_requested (_global/signal_bus.gd).
# Behavior & Mutations: Deducts price from currency_component, adds item to upgrade_inventory, calls purchasable.buy(), refreshes UI, and emits SignalBus.shop_item_purchased.
func _on_buy_requested(purchasable: PurchasableResource) -> void:
	if purchasable == null or purchasable.availability <= 0 or not _can_afford(purchasable):
		return

	var result = currency_component.reduce_balance(purchasable.price)
	if result is String:
		return

	if upgrade_inventory != null and purchasable.item is TurretUpgradeResource:
		upgrade_inventory.add_upgrade(purchasable.item as TurretUpgradeResource)

	purchasable.buy()
	_refresh_balance()
	info_panel.display_item(purchasable, _can_afford(purchasable))
	SignalBus.shop_item_purchased.emit(purchasable)
