class_name ShopItem extends PanelContainer
## A single shop item slot representing a PurchasableResource.
## Emits SignalBus.shop_item_selected when clicked.

const SOLD_OUT_MODULATE := Color(0.55, 0.55, 0.55, 0.85)
const SOLD_OUT_COUNT_COLOR := Color(1.0, 0.4, 0.4)

@export var purchasable: PurchasableResource = null

@onready var icon_rect: TextureRect = $IconRect
@onready var fallback_label: Label = $FallbackLabel
@onready var count: Label = $Count
@onready var card_background: TextureRect = get_node_or_null("%CardBackground")


# Callers: Godot Engine (on node ready).
# Behavior & Mutations: Sets mouse_filter to STOP and refreshes the slot's visuals.
func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	SignalBus.shop_item_purchased.connect(_on_item_purchased)
	_refresh_visuals()


# Caller: ShopCatalog._spawn_item (scenes/ui/shop/shop_catalog.gd).
# Mutates: purchasable, custom_minimum_size, size_flags_horizontal; refreshes visuals if ready.
func set_purchasable(data: PurchasableResource, is_special: bool = false) -> void:
	purchasable = data
	custom_minimum_size = Vector2(96, 128) if is_special else Vector2(56, 56)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL if is_special else Control.SIZE_FILL
	if is_node_ready():
		_refresh_visuals()

# Caller: ShopCatalog._spawn_item (scenes/ui/shop/shop_catalog.gd), after set_purchasable.
# Mutates: CardBackground texture/self_modulate, this panel's "panel" stylebox override, FallbackLabel color.
func apply_rarity(rarity: RarityResource) -> void:
	# Reset first so BASIC items (rarity == null) get the default look.
	if card_background != null:
		card_background.texture = null
		card_background.self_modulate = Color.WHITE
	remove_theme_stylebox_override("panel")
	fallback_label.remove_theme_color_override("font_color")

	if rarity == null:
		return

	fallback_label.add_theme_color_override("font_color", rarity.name_color)

	# Option B: frame art.
	if rarity.card_texture != null and card_background != null:
		card_background.texture = rarity.card_texture
		card_background.self_modulate = rarity.tint
		return

	# Option A fallback: tinted border on the theme's own ShopSlot style.
	var base := get_theme_stylebox("panel") as StyleBoxFlat
	var style: StyleBoxFlat = base.duplicate() if base != null else StyleBoxFlat.new()
	style.bg_color = rarity.tint.darkened(0.65)
	style.border_color = rarity.tint
	style.set_border_width_all(2)
	add_theme_stylebox_override("panel", style)
	
# Callers: ShopItem._ready, ShopItem.set_purchasable (scenes/ui/shop/shop_item.gd).
# Behavior & Mutations: Updates icon_rect, fallback_label, and tooltip_text from purchasable.item.
func _refresh_visuals() -> void:
	if purchasable == null or purchasable.item == null:
		icon_rect.texture = null
		icon_rect.visible = false
		fallback_label.text = ""
		fallback_label.visible = false
		tooltip_text = ""
		count.text = ""
		modulate = Color.WHITE
		return

	var item_name: String = purchasable.item.get("display_name") if purchasable.item.get("display_name") else "Item"
	var item_icon: Texture2D = purchasable.item.get("icon") as Texture2D
	var available_count: int = purchasable.availability
	var sold_out := available_count <= 0

	tooltip_text = "%s\nPrice: %.0f\nLeft: %d" % [item_name, purchasable.price, available_count]

	# Stock counter (bottom-right) is shown regardless of whether an icon exists.
	count.text = str(available_count)
	if sold_out:
		count.add_theme_color_override("font_color", SOLD_OUT_COUNT_COLOR)
	else:
		count.remove_theme_color_override("font_color")
	modulate = SOLD_OUT_MODULATE if sold_out else Color.WHITE

	if item_icon != null:
		icon_rect.texture = item_icon
		icon_rect.visible = true
		fallback_label.visible = false
	else:
		icon_rect.visible = false
		fallback_label.text = item_name.left(8)
		fallback_label.visible = true


# Callers: Godot Engine (GUI input on this Control).
# Behavior & Mutations: Emits SignalBus.shop_item_selected(purchasable) on left mouse button press.
func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if purchasable != null:
			SignalBus.shop_item_selected.emit(purchasable)


# Callers: SignalBus.shop_item_purchased (_global/signal_bus.gd).
# Behavior & Mutations: Refreshes this slot's stock counter when its own purchasable was bought.
func _on_item_purchased(bought: PurchasableResource) -> void:
	if bought == purchasable:
		_refresh_visuals()
