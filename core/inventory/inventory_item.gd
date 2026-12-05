class_name InventoryItem extends Resource
## Data entry describing a placeable world entity stored in BuildInventory.

enum Category {
	TERMINAL, ## Stored in CardContainer; non-stackable with per-instance rolled layout preview.
	HOTBAR,   ## Stored in Hotbar (turret, wire, lever); stackable.
}

@export var id: StringName = &""
@export var display_name: String = ""
@export var category: Category = Category.HOTBAR
@export var stackable: bool = true
@export var icon: Texture2D
@export var icon_tint: Color = Color.WHITE
## PackedScene of the world Node2D to spawn (must contain a DraggableBody child).
@export var scene: PackedScene

@export_group("Terminal Randomization")
## Optional TerminalData used when spawning a Terminal scene via Terminal.setup().
@export var terminal_data: TerminalData
## Deterministic seed passed to TerminalGenerator; 0 auto-rolls when added to inventory.
@export var terminal_seed: int = 0

@export_group("Information")
@export_multiline var description: String

## Cached randomized layout matching terminal_data + terminal_seed.
var terminal_layout: TerminalLayout = null


# Callers: BuildInventory, InventoryUI, InventoryCard.
# Behavior & Mutations: Returns true if this item belongs in the Terminal card tray; no state mutations.
func is_terminal() -> bool:
	return category == Category.TERMINAL or terminal_data != null


# Callers: BuildInventory._items_match (core/inventory/build_inventory.gd).
# Behavior & Mutations: Returns true if identical items should stack into one slot; no state mutations.
func is_stackable() -> bool:
	return stackable and not is_terminal()


# Callers: BuildInventory._prepare_entry, InventoryCard._refresh_visuals, BuildController._on_card_pressed.
# Behavior & Mutations: Rolls terminal_seed if 0 and caches terminal_layout from TerminalGenerator.generate().
func ensure_rolled_layout() -> TerminalLayout:
	if not terminal_data:
		return null
	if terminal_layout != null:
		return terminal_layout
	if terminal_seed == 0:
		terminal_seed = randi() | 1
	terminal_layout = TerminalGenerator.generate(terminal_data, terminal_seed)
	return terminal_layout
