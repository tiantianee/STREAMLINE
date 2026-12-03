class_name InventoryCard extends PanelContainer
## UI card inside CardContainer or Hotbar. Has no drag/grid logic; renders item preview
## (including randomized Terminal size & socket layout) and emits SignalBus.card_pressed(item).

@export var item: Resource = null
@export var socket_texture: Texture2D = preload("res://assets/texture/socket.png")

var count: int = 1

@onready var preview_area: Control = get_node_or_null("%PreviewArea")
@onready var terminal_preview: Control = get_node_or_null("%TerminalPreview")
@onready var icon_rect: TextureRect = get_node_or_null("%IconRect")
@onready var fallback_label: Label = get_node_or_null("%FallbackLabel")
@onready var info_label: Label = get_node_or_null("%InfoLabel")
@onready var count_label: Label = get_node_or_null("%CountLabel")


# Callers: Godot Engine (on node ready).
# Behavior & Mutations: Sets mouse_filter to STOP and refreshes card visuals from item and count.
func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	_refresh_visuals()


# Callers: InventoryUI._refresh_cards (scenes/ui/inventory/inventory.gd).
# Behavior & Mutations: Stores item and stack count, then refreshes visuals if ready.
func set_item(new_item: Resource, item_count: int = 1) -> void:
	item = new_item
	count = item_count
	if is_node_ready():
		_refresh_visuals()


# Callers: Godot Engine (GUI input on this Control).
# Behavior & Mutations: Consumes left mouse button press and emits SignalBus.card_pressed(item).
func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if item != null:
			accept_event()
			SignalBus.card_pressed.emit(item)


# Callers: InventoryCard._ready, InventoryCard.set_item (scenes/ui/inventory/inventory_card.gd).
# Behavior & Mutations: Updates card sizing, Terminal layout preview or hotbar icon, info_label, count_label, and tooltip_text.
func _refresh_visuals() -> void:
	_clear_terminal_preview()

	if item == null:
		if terminal_preview:
			terminal_preview.visible = false
		if icon_rect:
			icon_rect.texture = null
			icon_rect.visible = false
		if fallback_label:
			fallback_label.text = ""
			fallback_label.visible = false
		if info_label:
			info_label.text = ""
			info_label.visible = false
		if count_label:
			count_label.text = ""
		tooltip_text = ""
		return

	if _is_terminal_item():
		_render_terminal_card()
	else:
		_render_hotbar_card()


# Callers: InventoryCard._refresh_visuals (scenes/ui/inventory/inventory_card.gd).
# Behavior & Mutations: Configures card for a rolled Terminal item and builds its miniature NinePatchRect + socket preview.
func _render_terminal_card() -> void:
	custom_minimum_size = Vector2(92, 112)
	if preview_area:
		preview_area.custom_minimum_size = Vector2(72, 72)

	var tdata: TerminalData = _resolve_terminal_data()
	var layout: TerminalLayout = _resolve_terminal_layout()
	var item_name := _resolve_item_name()

	if icon_rect:
		icon_rect.visible = false
	if fallback_label:
		fallback_label.visible = false
	if count_label:
		count_label.text = ""

	if layout and tdata and terminal_preview:
		terminal_preview.visible = true
		_build_terminal_preview(tdata, layout)
		var sock_count := layout.get_socket_cells().size()
		if info_label:
			info_label.text = "%dx%d (%dS)" % [layout.size.x, layout.size.y, sock_count]
			info_label.visible = true
		tooltip_text = "%s\nSize: %dx%d\nSockets: %d" % [item_name, layout.size.x, layout.size.y, sock_count]
	else:
		if terminal_preview:
			terminal_preview.visible = false
		if info_label:
			info_label.text = item_name.left(10)
			info_label.visible = true
		tooltip_text = item_name


# Callers: InventoryCard._refresh_visuals (scenes/ui/inventory/inventory_card.gd).
# Behavior & Mutations: Configures card for a stackable hotbar item (turret, wire, lever) with icon and stack count.
func _render_hotbar_card() -> void:
	custom_minimum_size = Vector2(56, 56)
	if preview_area:
		preview_area.custom_minimum_size = Vector2(44, 44)
	if terminal_preview:
		terminal_preview.visible = false
	if info_label:
		info_label.visible = false

	var item_name := _resolve_item_name()
	var item_icon := _resolve_item_icon()
	var tint: Color = item.get("icon_tint") if item.get("icon_tint") is Color else Color.WHITE

	tooltip_text = "%s (x%d)" % [item_name, count] if count > 1 else item_name
	if count_label:
		count_label.text = "x%d" % count if count >= 1 else ""

	if icon_rect and item_icon != null:
		icon_rect.texture = item_icon
		icon_rect.modulate = tint
		icon_rect.visible = true
		if fallback_label:
			fallback_label.visible = false
	else:
		if icon_rect:
			icon_rect.visible = false
		if fallback_label:
			fallback_label.text = item_name.left(8)
			fallback_label.visible = true


# Callers: InventoryCard._render_terminal_card (scenes/ui/inventory/inventory_card.gd).
# Behavior & Mutations: Instantiates a scaled NinePatchRect and socket TextureRects inside terminal_preview matching layout.
func _build_terminal_preview(tdata: TerminalData, layout: TerminalLayout) -> void:
	var box_size := preview_area.custom_minimum_size if preview_area else Vector2(72, 72)
	var max_dim := float(maxi(layout.size.x, layout.size.y))
	var cell_px := floorf(minf((box_size.x - 4.0) / maxf(max_dim, 1.0), 30.0))
	var board_size := Vector2(layout.size) * cell_px
	var board_pos := (box_size - board_size) * 0.5

	var frame := NinePatchRect.new()
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.texture = tdata.texture if tdata.texture else _resolve_item_icon()
	frame.patch_margin_left = tdata.patch_margin
	frame.patch_margin_top = tdata.patch_margin
	frame.patch_margin_right = tdata.patch_margin
	frame.patch_margin_bottom = tdata.patch_margin
	frame.position = board_pos
	frame.size = board_size
	terminal_preview.add_child(frame)

	if not socket_texture:
		return

	var socket_size := Vector2.ONE * floorf(cell_px * 0.72)
	for cell in layout.get_socket_cells():
		var sock := TextureRect.new()
		sock.mouse_filter = Control.MOUSE_FILTER_IGNORE
		sock.texture = socket_texture
		sock.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		sock.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		sock.size = socket_size
		sock.position = Vector2(cell) * cell_px + (Vector2.ONE * cell_px - socket_size) * 0.5
		frame.add_child(sock)


# Callers: InventoryCard._refresh_visuals (scenes/ui/inventory/inventory_card.gd).
# Behavior & Mutations: Frees any dynamically created preview children inside terminal_preview.
func _clear_terminal_preview() -> void:
	if not terminal_preview:
		return
	for child in terminal_preview.get_children():
		terminal_preview.remove_child(child)
		child.queue_free()


# Callers: InventoryCard._refresh_visuals (scenes/ui/inventory/inventory_card.gd).
# Behavior & Mutations: Returns true if item is a Terminal entry; no state mutations.
func _is_terminal_item() -> bool:
	if item is InventoryItem:
		return (item as InventoryItem).is_terminal()
	return item is TerminalData


# Callers: InventoryCard._render_terminal_card (scenes/ui/inventory/inventory_card.gd).
# Behavior & Mutations: Returns the TerminalData associated with item; no state mutations.
func _resolve_terminal_data() -> TerminalData:
	if item is InventoryItem:
		return (item as InventoryItem).terminal_data
	if item is TerminalData:
		return item as TerminalData
	return null


# Callers: InventoryCard._render_terminal_card (scenes/ui/inventory/inventory_card.gd).
# Behavior & Mutations: Returns or generates the deterministic TerminalLayout for item.
func _resolve_terminal_layout() -> TerminalLayout:
	if item is InventoryItem:
		return (item as InventoryItem).ensure_rolled_layout()
	if item is TerminalData:
		return TerminalGenerator.generate(item as TerminalData, 1)
	return null


# Callers: InventoryCard._render_terminal_card, InventoryCard._render_hotbar_card (scenes/ui/inventory/inventory_card.gd).
# Behavior & Mutations: Resolves display_name or id from item; no state mutations.
func _resolve_item_name() -> String:
	var disp = item.get("display_name")
	if disp is String and not disp.is_empty():
		return disp
	var item_id = item.get("id")
	if item_id is StringName and item_id != &"":
		return String(item_id)
	return "Item"


# Callers: InventoryCard._render_hotbar_card, InventoryCard._build_terminal_preview (scenes/ui/inventory/inventory_card.gd).
# Behavior & Mutations: Resolves icon or texture from item; no state mutations.
func _resolve_item_icon() -> Texture2D:
	var tex = item.get("icon") as Texture2D
	if tex != null:
		return tex
	return item.get("texture") as Texture2D
