class_name UpgradeSlot extends PanelContainer
## A single square slot in the UpgradePanel that displays an equipped or available upgrade
## and supports click + drag-and-drop interactions.

signal slot_clicked(slot_index: int, upgrade: Resource)
signal upgrade_dropped(slot_index: int, upgrade: Resource, source_type: String, source_index: int)

@export var is_equipment_slot: bool = true
@export var is_ex_slot: bool = false

var slot_index: int = -1
var upgrade_data: Resource = null

@onready var icon_rect: TextureRect = $IconRect
@onready var fallback_label: Label = $FallbackLabel


func _ready() -> void:
	# Ensure the slot captures mouse clicks and drag events instead of passing them through.
	mouse_filter = Control.MOUSE_FILTER_STOP
	_refresh_visuals()


## Assigns an upgrade resource (or null for an empty slot) and updates the display.
func set_upgrade(upgrade: Resource, index: int = -1) -> void:
	upgrade_data = upgrade
	slot_index = index
	if is_node_ready():
		_refresh_visuals()


func _refresh_visuals() -> void:
	if upgrade_data == null:
		icon_rect.texture = null
		icon_rect.visible = false
		fallback_label.text = "EX" if is_ex_slot else ""
		fallback_label.visible = is_ex_slot
		tooltip_text = "EX Slot (Module Upgrade I/II/III)" if is_ex_slot else ("Empty Slot" if is_equipment_slot else "")
		return

	if upgrade_data is PluginUpgradeResource and not (upgrade_data as PluginUpgradeResource).description.is_empty():
		var pu := upgrade_data as PluginUpgradeResource
		tooltip_text = "%s\n%s" % [pu.display_name, pu.description]
	elif upgrade_data is TurretUpgradeResource:
		var t_up := upgrade_data as TurretUpgradeResource
		tooltip_text = "%s\nDamage: %+.1f\nInterval: %+.2fs" % [
			t_up.display_name,
			t_up.damage_bonus,
			-t_up.interval_reduction,
		]
	elif upgrade_data is ShieldUpgradeResource:
		var s_up := upgrade_data as ShieldUpgradeResource
		tooltip_text = "%s\nShield: %+.1f\nInterval: %+.2fs\nRadius: %+.1f" % [
			s_up.display_name,
			s_up.shield_protection,
			-s_up.interval_reduction,
			s_up.radius,
		]

	if upgrade_data.icon != null:
		icon_rect.texture = upgrade_data.icon
		icon_rect.visible = true
		fallback_label.visible = false
	else:
		icon_rect.visible = false
		fallback_label.text = upgrade_data.display_name.left(6)
		fallback_label.visible = true


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		slot_clicked.emit(slot_index, upgrade_data)


func _get_drag_data(_at_position: Vector2) -> Variant:
	if upgrade_data == null:
		return null

	# Show the upgrade icon (if available) under the cursor while dragging.
	var preview := TextureRect.new()
	preview.custom_minimum_size = Vector2(40, 40)
	preview.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	preview.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	preview.texture = upgrade_data.icon
	set_drag_preview(preview)

	# Package the upgrade and where it came from so the target slot knows how to handle the drop.
	return {
		"upgrade": upgrade_data,
		"source_type": "slot" if is_equipment_slot else "inventory",
		"source_index": slot_index,
	}


func _can_drop_data(_at_position: Vector2, data: Variant) -> bool:
	if not (data is Dictionary and data.has("upgrade") and data["upgrade"] is PluginUpgradeResource):
		return false
	if is_ex_slot:
		return data["upgrade"] is SlotUpgradeResource
	if is_equipment_slot:
		return not (data["upgrade"] is SlotUpgradeResource)
	return false


func _drop_data(_at_position: Vector2, data: Variant) -> void:
	if not _can_drop_data(Vector2.ZERO, data):
		return
	upgrade_dropped.emit(
		slot_index,
		data["upgrade"],
		data.get("source_type", ""),
		data.get("source_index", -1)
	)
