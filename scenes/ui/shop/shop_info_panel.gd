class_name ShopInfoPanel extends PanelContainer
## Right-hand Information Area displaying details of the selected PurchasableResource
## and a Buy button.

var current_purchasable: PurchasableResource = null

@onready var header_label: Label = $MarginContainer/VBoxContainer/HeaderLabel
@onready var icon_rect: TextureRect = $MarginContainer/VBoxContainer/IconRect
@onready var name_label: Label = $MarginContainer/VBoxContainer/NameLabel
@onready var category_label: Label = $MarginContainer/VBoxContainer/CategoryLabel
@onready var price_label: Label = $MarginContainer/VBoxContainer/PriceLabel
@onready var stock_label: Label = $MarginContainer/VBoxContainer/StockLabel
@onready var details_label: Label = $MarginContainer/VBoxContainer/DetailsLabel
@onready var buy_button: Button = $MarginContainer/VBoxContainer/BuyButton


# Callers: Godot Engine (on node ready).
# Behavior & Mutations: Connects buy_button.pressed to _on_buy_button_pressed and clears the panel.
func _ready() -> void:
	buy_button.pressed.connect(_on_buy_button_pressed)
	clear()


# Callers: ShopUI._on_item_selected, ShopUI._on_buy_requested (scenes/ui/shop/shop_ui.gd).
# Behavior & Mutations: Sets current_purchasable and updates icon, labels, and buy_button state.
func display_item(purchasable: PurchasableResource, can_afford: bool = true) -> void:
	current_purchasable = purchasable
	if purchasable == null or purchasable.item == null:
		clear()
		return

	var item := purchasable.item
	var item_name: String = item.get("display_name") if item.get("display_name") else "Unknown Item"
	var item_icon: Texture2D = item.get("icon") as Texture2D

	icon_rect.texture = item_icon
	icon_rect.visible = item_icon != null
	name_label.text = item_name
	category_label.text = "Tier: %s" % _get_price_tier(purchasable.price)
	price_label.text = "Price: $%.0f" % purchasable.price
	stock_label.text = "In stock: %d" % maxi(purchasable.availability, 0)
	details_label.text = _format_item_details(item)

	var in_stock := purchasable.availability > 0
	buy_button.disabled = not (can_afford and in_stock)
	if not in_stock:
		buy_button.text = "Sold Out"
	elif not can_afford:
		buy_button.text = "Not Enough Currency"
	else:
		buy_button.text = "Buy"


# Callers: ShopInfoPanel._ready, ShopInfoPanel.display_item (scenes/ui/shop/shop_info_panel.gd), ShopUI.open_shop (scenes/ui/shop/shop_ui.gd).
# Behavior & Mutations: Resets current_purchasable to null and clears all display labels, icon, and buy_button.
func clear() -> void:
	current_purchasable = null
	icon_rect.texture = null
	icon_rect.visible = false
	name_label.text = "Select an item"
	category_label.text = ""
	price_label.text = ""
	stock_label.text = ""
	details_label.text = ""
	buy_button.disabled = true
	buy_button.text = "Buy"
	buy_button.text = "Buy"
	apply_rarity(null)


# Callers: ShopInfoPanel.display_item (scenes/ui/shop/shop_info_panel.gd).
# Behavior & Mutations: Formats stat modifiers into a display string for TurretUpgradeData; no state mutations.
func _get_price_tier(price: float) -> String:
	if price <= 100.0:
		return "Early (~$100)"
	if price <= 500.0:
		return "Mid (~$500)"
	return "Late (~$1600+)"


func _format_item_details(item: Resource) -> String:
	if item is PluginUpgradeResource:
		var base := item as PluginUpgradeResource
		if not base.description.is_empty():
			return base.description
	if item is TurretUpgradeResource:
		var upgrade := item as TurretUpgradeResource
		if not upgrade.description.is_empty():
			return upgrade.description
		return "Damage: %+.1f\nInterval: %+.2fs\nRadius: %+.1f" % [
			upgrade.damage_bonus,
			-upgrade.interval_reduction,
			upgrade.radius,
		]
	if item is ShieldUpgradeResource:
		var shield_upg := item as ShieldUpgradeResource
		return "Shield HP: %+.0f\nHP: %+.0f\nRange: %+.0f" % [
			shield_upg.shield_protection,
			shield_upg.health_bonus,
			shield_upg.radius,
		]
	if item is InventoryItem:
		var inv_item := item as InventoryItem
		if not inv_item.description.is_empty():
			return inv_item.description
		return "Placeable. Goes to your build inventory."
	return ""


# Callers: buy_button.pressed signal (scenes/ui/shop/shop_info_panel.tscn).
# Behavior & Mutations: Emits SignalBus.shop_buy_requested(current_purchasable) if an item is selected.
func _on_buy_button_pressed() -> void:
	if current_purchasable != null:
		SignalBus.shop_buy_requested.emit(current_purchasable)


# Caller: ShopInfoPanel.clear, ShopUI._on_item_selected (scenes/ui/shop/shop_ui.gd).
# Mutates: name_label font colour, this panel's "panel" stylebox override.
func apply_rarity(rarity: RarityResource) -> void:
	# Reset first so BASIC items and an empty selection get the default look.
	remove_theme_stylebox_override("panel")
	name_label.remove_theme_color_override("font_color")
	if rarity == null:
		return

	name_label.add_theme_color_override("font_color", rarity.name_color)

	var base := get_theme_stylebox("panel") as StyleBoxFlat
	var style: StyleBoxFlat = base.duplicate() if base != null else StyleBoxFlat.new()
	style.border_color = rarity.tint
	style.set_border_width_all(2)
	add_theme_stylebox_override("panel", style)
