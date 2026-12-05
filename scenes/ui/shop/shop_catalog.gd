class_name ShopCatalog extends PanelContainer
## Left-hand SHOP WAVE catalog displaying randomized Special Items (non-BASIC)
## and Common Items (BASIC).

@export var item_scene: PackedScene = preload("res://scenes/ui/shop/shop_item.tscn")
@export var max_special_items: int = 4

@onready var special_items_container: HBoxContainer = $MarginContainer/VBoxContainer/SpecialItemsSection/SpecialItemsRow
@onready var common_items_container: HBoxContainer = $MarginContainer/VBoxContainer/CommonItemsSection/CommonItemsRow


# Callers: ShopUI.open_shop (scenes/ui/shop/shop_ui.gd).
# Behavior & Mutations: Clears both item rows, splits items into BASIC and non-BASIC, shuffles special items, and instantiates ShopItem nodes.
func populate(special_items: Array[PurchasableResource], basic_items: Array[PurchasableResource]) -> void:
	_clear_container(special_items_container)
	_clear_container(common_items_container)

	if item_scene == null:
		item_scene = load("res://scenes/ui/shop/shop_item.tscn") as PackedScene
	if item_scene == null:
		push_error("ShopCatalog: Could not load res://scenes/ui/shop/shop_item.tscn.")
		return

	var basic_items_list: Array[PurchasableResource] = []
	var special_items_list: Array[PurchasableResource] = []

	for entry in special_items:
		#if entry == null:
			#continue
		special_items_list.append(entry)
		
	for entry in basic_items:
		basic_items_list.append(entry)
			
	special_items_list.shuffle()

	var special_count := mini(special_items_list.size(), max_special_items)
	var picked_special: Array[PurchasableResource] = special_items_list.slice(0, special_count)
	picked_special.sort_custom(func(a: PurchasableResource, b: PurchasableResource) -> bool: return a.price < b.price)
	basic_items_list.sort_custom(func(a: PurchasableResource, b: PurchasableResource) -> bool: return a.price < b.price)

	for entry in picked_special:
		_spawn_item(entry, special_items_container, true)

	for basic_item in basic_items_list:
		_spawn_item(basic_item, common_items_container, false)


# Callers: ShopCatalog.populate (scenes/ui/shop/shop_catalog.gd).
# Behavior & Mutations: Instantiates item_scene, adds it as a child of parent, and configures it via set_purchasable.
func _spawn_item(data: PurchasableResource, parent: HBoxContainer, is_special: bool) -> void:
	var slot := item_scene.instantiate() as ShopItem
	parent.add_child(slot)
	slot.set_purchasable(data, is_special)


# Callers: ShopCatalog.populate (scenes/ui/shop/shop_catalog.gd).
# Behavior & Mutations: Queues all child nodes of container for deletion.
func _clear_container(container: Node) -> void:
	for child in container.get_children():
		child.queue_free()
		
# Function for probabilities
