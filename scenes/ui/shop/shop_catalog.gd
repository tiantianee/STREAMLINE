class_name ShopCatalog extends PanelContainer
## Left-hand SHOP WAVE catalog. Shows the already-rolled SPECIAL offer (top row)
## and the fixed BASIC items (bottom row).

@export var item_scene: PackedScene = preload("res://scenes/ui/shop/shop_item.tscn")

@onready var special_items_container: HBoxContainer = $MarginContainer/VBoxContainer/SpecialItemsSection/SpecialItemsRow
@onready var common_items_container: HBoxContainer = $MarginContainer/VBoxContainer/CommonItemsSection/CommonItemsRow


# Caller: ShopUI.open_shop (scenes/ui/shop/shop_ui.gd).
# Mutates: both item rows (cleared, then refilled). Special row keeps the rolled order; basic row is price-sorted.
func populate(
		special_items: Array[PurchasableResource],
		basic_items: Array[PurchasableResource],
		rarity_by_category: Dictionary = {}) -> void:
	_clear_container(special_items_container)
	_clear_container(common_items_container)

	if item_scene == null:
		item_scene = load("res://scenes/ui/shop/shop_item.tscn") as PackedScene
	if item_scene == null:
		push_error("ShopCatalog: Could not load res://scenes/ui/shop/shop_item.tscn.")
		return

	# Copy so sorting never reorders the caller's array.
	var basic_sorted: Array[PurchasableResource] = basic_items.duplicate()
	basic_sorted.sort_custom(func(a: PurchasableResource, b: PurchasableResource) -> bool: return a.price < b.price)

	for entry in special_items:
		var rarity := rarity_by_category.get(entry.category) as RarityResource
		_spawn_item(entry, special_items_container, true, rarity)

	for basic_item in basic_sorted:
		_spawn_item(basic_item, common_items_container, false, null)


# Caller: ShopCatalog.populate.
# Caller: ShopCatalog.populate.
# Mutates: adds a ShopItem child to parent, configures it, and applies its rarity look.
func _spawn_item(
		data: PurchasableResource,
		parent: HBoxContainer,
		is_special: bool,
		rarity: RarityResource) -> void:
	var slot := item_scene.instantiate() as ShopItem
	parent.add_child(slot)
	slot.set_purchasable(data, is_special)
	slot.apply_rarity(rarity)


# Callers: ShopCatalog.populate (scenes/ui/shop/shop_catalog.gd).
# Behavior & Mutations: Queues all child nodes of container for deletion.
func _clear_container(container: Node) -> void:
	for child in container.get_children():
		child.queue_free()
		
# Function for probabilities
