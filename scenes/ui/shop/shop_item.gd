class_name ShopItem extends PanelContainer
## A single shop item slot representing a PurchasableResource.
## Emits SignalBus.shop_item_selected when clicked.

const SOLD_OUT_MODULATE := Color(0.55, 0.55, 0.55, 0.85)
const SOLD_OUT_COUNT_COLOR := Color(1.0, 0.4, 0.4)
const CARD_GENERAL := preload("res://assets/texture/ui/card_contianer_general.png")
const CARD_TURRET := preload("res://assets/texture/ui/card_contianer_turret.png")
const CARD_SHIELD := preload("res://assets/texture/ui/card_contianer_shield.png")
const CARD_TEXTURE_MARGIN := 16.0
const CARD_SIZE := Vector2(96,96)

@export var purchasable: PurchasableResource = null
## Optional rarity icon sheet; frames are ordered by PurchasableResource.Shopping_Category (set RarityIcon.hframes/vframes to match).
@export var rarity_icon_sheet: Texture2D = null
## Sheet frame used for COMMON; rarer categories use the following frames (set 0 if the sheet includes BASIC).
@export var rarity_frame_offset: int = 1
## Rendered size of the rarity badge; zero keeps the sheet's native frame size.
@export var rarity_icon_size: Vector2 = Vector2.ZERO

@onready var icon_rect: TextureRect = $IconRect
@onready var fallback_label: Label = $FallbackLabel
@onready var count: Label = $Count
@onready var rarity_icon: Sprite2D = $RarityIcon


# Callers: Godot Engine (on node ready).
# Behavior & Mutations: Sets mouse_filter to STOP and refreshes the slot's visuals.
func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	if rarity_icon_sheet and rarity_icon:
		rarity_icon.texture = rarity_icon_sheet
	SignalBus.shop_item_purchased.connect(_on_item_purchased)
	_refresh_visuals()


# Caller: ShopCatalog._spawn_item (scenes/ui/shop/shop_catalog.gd).
# Mutates: purchasable, custom_minimum_size, size_flags_horizontal, panel stylebox; refreshes visuals if ready.
func set_purchasable(data: PurchasableResource, is_special: bool = false) -> void:
	purchasable = data
	custom_minimum_size = CARD_SIZE
	size_flags_horizontal = Control.SIZE_FILL
	_apply_card_style(data, is_special)
	if is_node_ready():
		_refresh_visuals()


# Caller: ShopCatalog._spawn_item (scenes/ui/shop/shop_catalog.gd).
# Mutates: RarityIcon visibility, frame and scale (badge stays rarity_icon_size regardless of sheet frame size).
func set_rarity(rarity: RarityResource) -> void:
	if rarity_icon == null:
		return
	rarity_icon.visible = rarity != null and rarity_icon.texture != null
	if not rarity_icon.visible:
		return
	var max_frame := maxi(rarity_icon.hframes * rarity_icon.vframes - 1, 0)
	rarity_icon.frame = clampi(rarity.category - rarity_frame_offset, 0, max_frame)
	var texture_size := rarity_icon.texture.get_size()
	var frame_size := Vector2(
		texture_size.x / maxi(rarity_icon.hframes, 1),
		texture_size.y / maxi(rarity_icon.vframes, 1)
	)
	if rarity_icon_size != Vector2.ZERO and frame_size.x > 0.0 and frame_size.y > 0.0:
		rarity_icon.scale = rarity_icon_size / frame_size


# Caller: ShopItem.set_purchasable (scenes/ui/shop/shop_item.gd).
# Mutates: this panel's "panel" stylebox to the card frame matching the item type.
func _apply_card_style(data: PurchasableResource, is_special: bool) -> void:
	var texture := _get_card_texture(data, is_special)
	if texture == null:
		return
	var style := StyleBoxTexture.new()
	style.texture = texture
	style.texture_margin_left = CARD_TEXTURE_MARGIN
	style.texture_margin_top = CARD_TEXTURE_MARGIN
	style.texture_margin_right = CARD_TEXTURE_MARGIN
	style.texture_margin_bottom = CARD_TEXTURE_MARGIN
	add_theme_stylebox_override("panel", style)


# Caller: ShopItem._apply_card_style (scenes/ui/shop/shop_item.gd).
# Mutates: nothing. Returns the general frame, or the turret/shield frame for special upgrades.
func _get_card_texture(data: PurchasableResource, is_special: bool) -> Texture2D:
	if is_special and data != null:
		if data.item is ShieldUpgradeResource:
			return CARD_SHIELD
		if data.item is TurretUpgradeResource:
			return CARD_TURRET
	return CARD_GENERAL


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
