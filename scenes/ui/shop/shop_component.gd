class_name ShopUI extends Control
## Main Shop UI combining ShopCatalog (left) and ShopInfoPanel (right).
## Call open_shop() to populate and show the shop.

@export_dir var shop_folder: String = "res://data/shop_items"
@export var currency_component: CurrencyComponent
@export var upgrade_inventory: UpgradeInventory
@export var build_inventory: BuildInventory

@export var rarities: Array[RarityResource]
@export var special_slot_count: int = 4
@export var base_refresh_cost: float = 20.0
@export var free_refreshes_per_wave: int = 1

# Current SPECIAL offer; stays fixed until the next cycle.
var _current_offer: Array[PurchasableResource] = []
# category -> RarityResource lookup for ShopItem styling.
var _rarity_by_category: Dictionary = {}
var _current_wave: int = 1
var _free_refreshes_left: int = 1
var _paid_refreshes_used: int = 0

@onready var catalog: ShopCatalog = get_node_or_null("%ShopCatalog")
@onready var info_panel: ShopInfoPanel = get_node_or_null("%ShopInfoPanel")
@onready var balance_label: Label = get_node_or_null("%BalanceLabel")
@onready var refresh_button: Button = get_node_or_null("%RefreshButton")
@onready var close_button: Button = get_node_or_null("%CloseButton")

# All items loaded from shop_folder (runtime copies, safe to modify).
var _all_items: Array[PurchasableResource] = []


# Entry point when we are trying to use Interact System
func start_interaction() -> void:
	open_shop()


# Caller: Godot Engine (on node ready).
# Mutates: _all_items, _rarity_by_category, _current_offer, visibility, SignalBus connections.
func _ready() -> void:
	if build_inventory == null:
		build_inventory = get_tree().get_first_node_in_group("build_inventory") as BuildInventory
	_all_items = _load_items(shop_folder)
	for rarity in rarities:
		if rarity != null:
			_rarity_by_category[rarity.category] = rarity
	_free_refreshes_left = free_refreshes_per_wave
	_paid_refreshes_used = 0
	roll_offer()
	visible = false
	SignalBus.shop_item_selected.connect(_on_item_selected)
	SignalBus.shop_buy_requested.connect(_on_buy_requested)
	if refresh_button != null:
		refresh_button.pressed.connect(_on_refresh_pressed)
	if close_button != null:
		close_button.pressed.connect(close_shop)
	# Example: start a new shop cycle whenever a wave ends (use your own signal name).
	# SignalBus.wave_ended.connect(new_cycle)


# Callers: ShopUI._ready.
# Behavior & Mutations: Loads every PurchasableResource .tres in path, duplicates it, and fills its stock; returns the copies.
func _load_items(path: String) -> Array[PurchasableResource]:
	var result: Array[PurchasableResource] = []
	for file in DirAccess.get_files_at(path):
		file = file.trim_suffix(".remap")  # needed in exported builds
		if not file.ends_with(".tres"):
			continue
		var res := load(path.path_join(file)) as PurchasableResource
		if res == null:
			continue
		var copy := res.duplicate() as PurchasableResource
		copy.restock()  # sets availability = max_availability
		result.append(copy)
	for sub_dir in DirAccess.get_directories_at(path):
		result.append_array(_load_items(path.path_join(sub_dir)))
	return result


# Callers: ShopUI.open_shop.
# Behavior & Mutations: Appends each item to basic_items (category BASIC) or special_items (everything else).
func categorize_item(
		all_items: Array[PurchasableResource],
		special_items: Array[PurchasableResource],
		basic_items: Array[PurchasableResource]) -> void:
	for item in all_items:
		if item.category == PurchasableResource.Shopping_Category.BASIC:
			basic_items.append(item)
		else:
			special_items.append(item)


# Caller: ShopUI.new_cycle, external scripts.
# Mutates: every item's stock only. It no longer re-populates the UI or re-rolls.
func restock_all() -> void:
	for item in _all_items:
		item.restock()


# Caller: External game/wave/UI scripts, ShopUI.start_interaction, ShopUI.new_cycle.
# Mutates: visible, catalog rows, info_panel, balance_label; emits SignalBus.shop_opened.
func open_shop() -> void:
	var special_items: Array[PurchasableResource] = []
	var basic_items: Array[PurchasableResource] = []
	categorize_item(_all_items, special_items, basic_items)

	if _current_offer.is_empty():
		roll_offer()

	visible = true
	catalog.populate(_current_offer, basic_items, _rarity_by_category)
	info_panel.clear()
	_refresh_balance()
	_update_refresh_button()
	SignalBus.shop_opened.emit()


# Caller: close_button.pressed (scenes/ui/shop/shop_ui.tscn) or external scripts.
# Mutates: visible; emits SignalBus.shop_closed. Does not restock or re-roll.
func close_shop() -> void:
	visible = false
	SignalBus.shop_closed.emit()


# Callers: ShopUI.open_shop, ShopUI._on_buy_requested.
# Behavior & Mutations: Updates balance_label.text from currency_component.balance.
func _refresh_balance() -> void:
	if currency_component != null:
		balance_label.text = "Balance: %.0f" % currency_component.balance
	else:
		balance_label.text = "Balance: --"


# Caller: UpgradeSellComponent.get_sell_price (core/shop_and_currency/upgrade_sell_component.gd).
# Mutates: nothing. Returns the shop price for an item resource, or 0 when it is not sold here.
func get_price_for(item: Resource) -> float:
	if item == null:
		return 0.0
	for purchasable in _all_items:
		if purchasable != null and purchasable.item == item:
			return purchasable.price
	return 0.0


# Caller: ShopUI._on_item_selected, ShopUI._on_buy_requested.
# Behavior & Mutations: Returns whether currency_component.balance >= purchasable.price; no state mutations.
func _can_afford(purchasable: PurchasableResource) -> bool:
	if currency_component == null or purchasable == null:
		return false
	return currency_component.balance >= purchasable.price


# Caller: SignalBus.shop_item_selected (_global/signal_bus.gd).
# Mutates: info_panel contents and rarity colours.
func _on_item_selected(purchasable: PurchasableResource) -> void:
	if purchasable == null:
		return
	info_panel.display_item(purchasable, _can_afford(purchasable))
	info_panel.apply_rarity(get_rarity(purchasable.category))


# Caller: SignalBus.shop_buy_requested (_global/signal_bus.gd).
# Mutates: currency balance, upgrade_inventory or build_inventory, the item's stock, UI; emits SignalBus.shop_item_purchased.
func _on_buy_requested(purchasable: PurchasableResource) -> void:
	if purchasable == null or purchasable.availability <= 0 or not _can_afford(purchasable):
		return

	# Refuse before charging if we have nowhere to put the item.
	if purchasable.item is InventoryItem and build_inventory == null:
		push_warning("ShopUI: build_inventory is not assigned; purchase cancelled.")
		return

	var result = currency_component.reduce_balance(purchasable.price)
	if result is String:
		return

	if upgrade_inventory != null and purchasable.item is PluginUpgradeResource:
		upgrade_inventory.add_upgrade(purchasable.item as PluginUpgradeResource)
	elif build_inventory != null and purchasable.item is InventoryItem:
		build_inventory.add_item(purchasable.item as InventoryItem)

	purchasable.buy()
	AudioManager.play_sfx(&"buy")
	_refresh_balance()
	_update_refresh_button()
	info_panel.display_item(purchasable, _can_afford(purchasable))
	SignalBus.shop_item_purchased.emit(purchasable)


func get_refresh_cost() -> float:
	if _free_refreshes_left > 0:
		return 0.0
	return base_refresh_cost * pow(2.0, float(_paid_refreshes_used))


func _on_refresh_pressed() -> void:
	var cost := get_refresh_cost()
	if cost > 0.0:
		if currency_component == null or currency_component.balance < cost:
			return
		var result = currency_component.reduce_balance(cost)
		if result is String:
			return
		_paid_refreshes_used += 1
	else:
		_free_refreshes_left -= 1

	# Reroll special offer ONLY (no restock_all, BASIC row untouched).
	roll_offer()
	var special_items: Array[PurchasableResource] = []
	var basic_items: Array[PurchasableResource] = []
	categorize_item(_all_items, special_items, basic_items)
	catalog.populate(_current_offer, basic_items, _rarity_by_category)
	info_panel.clear()
	_refresh_balance()
	_update_refresh_button()


func _update_refresh_button() -> void:
	if refresh_button == null:
		return
	var cost := get_refresh_cost()
	if cost <= 0.0:
		refresh_button.text = "Refresh (FREE)"
		refresh_button.disabled = false
	else:
		refresh_button.text = "Refresh ($%.0f)" % cost
		refresh_button.disabled = currency_component == null or currency_component.balance < cost

# Caller: ShopUI._ready, ShopUI.new_cycle.
# Mutates: _current_offer (replaced with a fresh weighted pick of special_slot_count items).
func roll_offer() -> void:
	var special_items: Array[PurchasableResource] = []
	var basic_items: Array[PurchasableResource] = []
	categorize_item(_all_items, special_items, basic_items)
	_current_offer = ShopRoller.pick_for_wave(special_items, rarities, special_slot_count, _current_wave)


# Caller: wave-end signal, WaveHandler.end_wave(), external game scripts.
# Mutates: _current_wave, every item's stock, _current_offer; re-populates the catalog if the shop is open.
func new_cycle(wave: int = -1) -> void:
	if wave > 0:
		_current_wave = wave
	_free_refreshes_left = free_refreshes_per_wave
	_paid_refreshes_used = 0
	restock_all()
	roll_offer()
	if visible:
		open_shop()


# Caller: ShopItem / ShopCatalog when styling a card.
# Mutates: nothing. Returns the RarityResource for a category, or null (BASIC has none).
func get_rarity(category: PurchasableResource.Shopping_Category) -> RarityResource:
	var normalized := PurchasableResource.Shopping_Category.RARE if category == PurchasableResource.Shopping_Category.UNCOMMON else category
	return _rarity_by_category.get(normalized) as RarityResource

#IMPORTANT: DEBUG ONLY
# Caller: Godot Engine (any unhandled key press, even while the shop is hidden).
# Mutates: via new_cycle(): all item stock, _current_offer, and the catalog if the shop is open.
func _unhandled_input(event: InputEvent) -> void:
	if not OS.is_debug_build():
		return
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_F6:
		new_cycle()
		_debug_print_offer()


# Caller: ShopUI._unhandled_input (debug only).
# Mutates: nothing. Prints the current offer's names and rarities to the Output panel.
func _debug_print_offer() -> void:
	var lines: PackedStringArray = []
	for item in _current_offer:
		var item_name: String = item.item.get("display_name") if item.item != null and item.item.get("display_name") else "Item"
		lines.append("%s (%s)" % [item_name, PurchasableResource.Shopping_Category.find_key(item.category)])
	print("[Shop] New cycle offer: ", ", ".join(lines))
