class_name RarityResource extends Resource
## Data for one rarity tier: how often it rolls and how its shop card looks.
## Pure data, so no functions and nothing to mutate.

@export var category: PurchasableResource.Shopping_Category = PurchasableResource.Shopping_Category.COMMON
@export var display_name: String = "Common"

## Relative roll weight. Weights don't need to add up to 100.
@export_range(0.0, 100.0, 0.1) var weight: float = 10.0

@export_group("Card Look")
## Optional card frame art. If null, ShopItem falls back to a tinted StyleBoxFlat.
@export var card_texture: Texture2D
@export var tint: Color = Color.WHITE
@export var name_color: Color = Color.WHITE
