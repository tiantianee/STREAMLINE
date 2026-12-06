class_name UpgradePanel extends PanelContainer
## Generic 3-column upgrade UI:
## Left: Target stats | Middle: Editable equipment slots | Right: Available upgrades inventory.

@export var default_max_slots: int = 5
@export var slot_scene: PackedScene = preload("res://scenes/ui/upgrade/upgrade_slot.tscn")
@export var inventory: UpgradeInventory
## If true, the panel resizes itself to its content instead of keeping the size set in the scene.
@export var fit_to_content: bool = true

var max_slots: int = 5
var target: Node = null
var _ex_slot: UpgradeSlot = null

# @onready variables are only populated after the node enters the scene tree and _ready() runs.
# Using get_node_or_null() prevents hard crashes if the script is attached to a node missing these children.
@onready var title_label: Label = get_node_or_null("MarginContainer/VBoxContainer/StatsColumn/TitleLabel")
@onready var damage_label: Label = get_node_or_null("MarginContainer/VBoxContainer/StatsColumn/DamageLabel")
@onready var reload_label: Label = get_node_or_null("MarginContainer/VBoxContainer/StatsColumn/ReloadLabel")
@onready var range_label: Label = get_node_or_null("MarginContainer/VBoxContainer/StatsColumn/RangeLabel")
@onready var slots_container: HBoxContainer = get_node_or_null("MarginContainer/VBoxContainer/SlotsColumn/SlotsContainer")
@onready var inventory_grid: GridContainer = get_node_or_null("MarginContainer/VBoxContainer/InventoryColumn/ScrollContainer/InventoryGrid")
@onready var sell_value_label: Label = get_node_or_null("%SellValueLabel")
@onready var sell_button: Button = get_node_or_null("%SellButton")
@onready var no_up: Label = get_node_or_null("%NoUp")


# Callers: Godot Engine (on node ready).
# Behavior & Mutations: Hides the panel until an upgradable target is clicked, validates UI children, and connects SignalBus + inventory signals.
func _ready() -> void:
	# Start hidden immediately even if required child nodes are missing.
	visible = false
	if slots_container == null or inventory_grid == null:
		push_error("UpgradePanel: Missing UI child nodes. Make sure you instantiate upgrade_panel.tscn instead of attaching upgrade_panel.gd to an empty node.")
		return

	# Fallback in case the Inspector cleared slot_scene or preload didn't resolve yet.
	if slot_scene == null:
		slot_scene = load("res://scenes/ui/upgrade/upgrade_slot.tscn") as PackedScene
	if slot_scene == null:
		push_error("UpgradePanel: Could not load res://scenes/ui/upgrade/upgrade_slot.tscn.")
		return

	if SignalBus.has_signal("turret_upgrades_changed"):
		SignalBus.turret_upgrades_changed.connect(_on_target_upgrades_changed)
	if SignalBus.has_signal("upgradable_clicked"):
		SignalBus.upgradable_clicked.connect(bind_target)
	if SignalBus.has_signal("upgrade_panel_toggled"):
		SignalBus.upgrade_panel_toggled.connect(_on_upgrade_panel_toggled)
	if inventory:
		inventory.inventory_changed.connect(_refresh_inventory)
	if sell_button:
		sell_button.pressed.connect(_on_sell_pressed)
	_rebuild_equipment_slots()
	_refresh_inventory()
	_refresh_sell()
	# If bind_target() was called before _ready() ran, apply the stats and slots now.
	if target != null:
		_refresh_stats()
		_refresh_equipment_slots()


## Caller: Godot Engine (every frame).
## Mutates: global_position; closes the panel if the target was freed.
func _process(_delta: float) -> void:
	if not visible:
		return
	# Target was destroyed (e.g. killed by an enemy) while the panel was open.
	if not _has_valid_target():
		close_panel()
		return
	if fit_to_content:
		_fit_to_content()
	if target is Node2D:
		var screen_pos: Vector2 = (target as Node2D).get_global_transform_with_canvas().origin
		global_position = screen_pos + Vector2(-size.x * 0.5, -size.y - 32.0)


## Caller: UpgradePanel._process (upgrade_panel.gd).
## Mutates: size to the panel's combined minimum size so it grows/shrinks with its content.
func _fit_to_content() -> void:
	var min_size := get_combined_minimum_size()
	if size != min_size:
		size = min_size

func _on_upgrade_panel_toggled(is_open: bool, _toggled_target: Node) -> void:
	if not is_open and visible:
		visible = false
		target = null


# Use _input instead of _unhandled_input so clicking outside still closes the panel
# even if a background Control/Grid consumes the mouse event.
func _input(event: InputEvent) -> void:
	if not visible:
		return
	# Close the panel when the player left-clicks outside its bounding box.
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if not get_global_rect().has_point(get_global_mouse_position()):
			close_panel()


## Hides the panel and clears the current target.
func close_panel() -> void:
	visible = false
	target = null
	if SignalBus.has_signal("upgrade_panel_toggled"):
		SignalBus.upgrade_panel_toggled.emit(false, null)


## Caller: any function that reads target.
## Mutates: target (cleared when the bound object was freed). Returns the target, or null when missing/freed.
func _get_valid_target() -> Node:
	if target != null and not is_instance_valid(target):
		target = null
	return target


## Caller: functions that only need to know whether a live target is bound.
## Mutates: target (cleared when the bound object was freed).
func _has_valid_target() -> bool:
	return _get_valid_target() != null


## Binds this panel to an upgradable target (e.g., BasicTurret) and shows it.
## Clicking the same target while open toggles the panel closed.
func bind_target(new_target: Node) -> void:
	if new_target == null:
		close_panel()
		return
	if new_target == target and visible:
		close_panel()
		return

	target = new_target
	visible = true
	if SignalBus.has_signal("upgrade_panel_toggled"):
		SignalBus.upgrade_panel_toggled.emit(true, target)
	# Read slot capacity from the target (supports dynamic EX slot expansion).
	var new_max_slots: int = _resolve_target_max_slots()
	if new_max_slots != max_slots:
		max_slots = new_max_slots
		if is_node_ready():
			_rebuild_equipment_slots()

	# Guard against bind_target() being called before _ready() initializes @onready nodes.
	if not is_node_ready():
		return
	_refresh_stats()
	_refresh_equipment_slots()
	_refresh_inventory()
	_refresh_sell()


## Assigns or swaps the UpgradeInventory source at runtime.
func set_inventory(new_inventory: UpgradeInventory) -> void:
	if inventory and inventory.inventory_changed.is_connected(_refresh_inventory):
		inventory.inventory_changed.disconnect(_refresh_inventory)
	inventory = new_inventory
	if inventory:
		inventory.inventory_changed.connect(_refresh_inventory)
	_refresh_inventory()


func _rebuild_equipment_slots() -> void:
	for child in slots_container.get_children():
		child.queue_free()

	# Dedicated EX Slot for Module Upgrade I / II / III
	_ex_slot = slot_scene.instantiate() as UpgradeSlot
	_ex_slot.is_equipment_slot = false
	_ex_slot.is_ex_slot = true
	_ex_slot.modulate = Color(1.0, 0.88, 0.45, 1.0)
	slots_container.add_child(_ex_slot)
	_ex_slot.set_upgrade(null, -1)
	_ex_slot.slot_clicked.connect(_on_ex_slot_clicked)
	_ex_slot.upgrade_dropped.connect(_on_ex_slot_dropped)

	for i in range(max_slots):
		var slot: UpgradeSlot = slot_scene.instantiate()
		slot.is_equipment_slot = true
		slots_container.add_child(slot)
		slot.set_upgrade(null, i)
		slot.slot_clicked.connect(_on_equipment_slot_clicked)
		slot.upgrade_dropped.connect(_on_equipment_slot_dropped)


## Caller: bind_target(), _ready(), _on_target_upgrades_changed() (upgrade_panel.gd).
## Mutates: title_label.text, damage_label.text, reload_label.text.
func _refresh_stats() -> void:
	var t := _get_valid_target()
	if t == null:
		title_label.text = "No Target"
		damage_label.text = "Damage: -"
		reload_label.text = "Reload Speed: -"
		if range_label:
			range_label.text = "Range: -"
		return

	title_label.text = t.name
	if t is ShieldPlugin:
		var shield := t as ShieldPlugin
		damage_label.text = "Shield: %.1f" % shield.get_shield_protection()
		reload_label.text = "Recharge: %.2fs" % shield.get_interval()
		if range_label:
			range_label.text = "Range: %.0f" % shield.get_range()
		return

	if t.has_method("get_damage"):
		damage_label.text = "Damage: %.1f" % t.get_damage()
	if t.has_method("get_interval"):
		reload_label.text = "Reload Speed: %.2fs" % t.get_interval()
	if range_label and t.has_method("get_range"):
		range_label.text = "Range: %.0f" % t.get_range()


## Syncs the middle equipment slot squares and EX slot with the target's upgrades.
func _refresh_equipment_slots() -> void:
	if slots_container == null:
		return
	var t := _get_valid_target()
	if t == null:
		return
	var target_max := _resolve_target_max_slots()
	if target_max != max_slots:
		max_slots = target_max
		_rebuild_equipment_slots()

	if _ex_slot != null:
		var ex_item: SlotUpgradeResource = t.get_ex_upgrade() if t.has_method("get_ex_upgrade") else null
		_ex_slot.set_upgrade(ex_item, -1)

	var raw_upgrades = t.get("upgrades")
	var equipped: Array = raw_upgrades if raw_upgrades is Array else []
	var eq_idx := 0
	for child in slots_container.get_children():
		var slot := child as UpgradeSlot
		if not slot or slot.is_ex_slot:
			continue
		var upgrade: PluginUpgradeResource = equipped[eq_idx] if eq_idx < equipped.size() else null
		slot.set_upgrade(upgrade, eq_idx)
		eq_idx += 1


## Rebuilds the right-side available upgrades grid from UpgradeInventory and toggles the empty label.
func _refresh_inventory() -> void:
	if inventory_grid == null:
		return
	for child in inventory_grid.get_children():
		child.queue_free()

	var shown_count := 0
	if inventory:
		for i in range(inventory.available_upgrades.size()):
			var item: PluginUpgradeResource = inventory.available_upgrades[i]
			if not _is_compatible_with_target(item):
				continue
			var slot: UpgradeSlot = slot_scene.instantiate()
			slot.is_equipment_slot = false
			inventory_grid.add_child(slot)
			slot.set_upgrade(item, i)
			slot.slot_clicked.connect(_on_inventory_slot_clicked)
			shown_count += 1

	if no_up:
		no_up.visible = shown_count == 0


func _is_compatible_with_target(upgrade: PluginUpgradeResource) -> bool:
	if upgrade == null:
		return false
	if upgrade is SlotUpgradeResource:
		return true
	var t := _get_valid_target()
	if t is ShieldPlugin:
		return upgrade is ShieldUpgradeResource
	if t is BasicTurret:
		return upgrade is TurretUpgradeResource
	return true
## Caller: bind_target(), _ready(), _on_target_upgrades_changed() (upgrade_panel.gd).
## Mutates: sell_button.visible/disabled/tooltip_text, sell_value_label.text/visible.
func _refresh_sell() -> void:
	if sell_button == null or sell_value_label == null:
		return
	var sell := _get_sell_component()
	if sell == null:
		sell_button.visible = false
		sell_value_label.visible = false
		return
	var can_sell := sell.can_sell()
	sell_button.visible = true
	sell_value_label.visible = true
	sell_value_label.text = "Sell: $%.0f" % sell.get_sell_value()
	sell_button.disabled = not can_sell
	sell_button.tooltip_text = "" if can_sell else sell.get_block_reason()


## Caller: _refresh_sell() and _on_sell_pressed() (upgrade_panel.gd).
## Mutates: nothing. Returns the bound target's SellComponent, or null when it has none.
func _get_sell_component() -> SellComponent:
	var t := _get_valid_target()
	if t == null:
		return null
	var from_target = t.get("sell_component")
	if from_target is SellComponent:
		return from_target
	return t.get_node_or_null("SellComponent") as SellComponent


## Caller: sell_button.pressed (upgrade_panel.tscn).
## Mutates: the target (freed by SellComponent.sell()); closes the panel on success.
func _on_sell_pressed() -> void:
	var sell := _get_sell_component()
	if sell == null or not sell.can_sell():
		_refresh_sell()
		return
	if sell.sell():
		close_panel()


func _on_target_upgrades_changed(changed_target: Node) -> void:
	# Ignore signals from other turrets/objects that aren't currently selected.
	if target != null and not is_instance_valid(target):
		close_panel()
		return
	
	if changed_target == target:
		_refresh_stats()
		_refresh_equipment_slots()
		_refresh_sell()


func _on_equipment_slot_clicked(slot_index: int, upgrade: Resource) -> void:
	if not _has_valid_target() or upgrade == null:
		return
	if target.has_method("remove_upgrade_at"):
		target.remove_upgrade_at(slot_index)
		if inventory and upgrade is PluginUpgradeResource:
			inventory.add_upgrade(upgrade as PluginUpgradeResource)


func _on_ex_slot_clicked(_slot_index: int, upgrade: Resource) -> void:
	if not _has_valid_target() or upgrade == null:
		return
	if target.has_method("remove_ex_upgrade"):
		var returned: Array = target.remove_ex_upgrade()
		if inventory:
			for item in returned:
				if item is PluginUpgradeResource:
					inventory.add_upgrade(item as PluginUpgradeResource)


func _on_ex_slot_dropped(_slot_index: int, upgrade: Resource, source_type: String, source_index: int) -> void:
	if not _has_valid_target() or source_type != "inventory" or not (upgrade is SlotUpgradeResource):
		return
	if target.has_method("equip_ex_upgrade") and target.equip_ex_upgrade(upgrade as SlotUpgradeResource):
		if inventory:
			inventory.remove_upgrade_at(source_index)


func _on_inventory_slot_clicked(inv_index: int, upgrade: Resource) -> void:
	if not _has_valid_target() or upgrade == null:
		return
	if upgrade is SlotUpgradeResource:
		if target.has_method("equip_ex_upgrade") and target.equip_ex_upgrade(upgrade as SlotUpgradeResource):
			if inventory:
				inventory.remove_upgrade_at(inv_index)
		return
	if not _target_accepts(upgrade):
		return
	var equipped: Array = target.get("upgrades")
	if equipped != null and equipped.size() >= max_slots:
		return
	if target.has_method("add_upgrade"):
		var accepted = target.add_upgrade(upgrade)
		if accepted == false:
			return
		if inventory:
			inventory.remove_upgrade_at(inv_index)


func _on_equipment_slot_dropped(_target_slot: int, upgrade: Resource, source_type: String, source_index: int) -> void:
	# Only accept drops coming from the inventory list. EX upgrades go in the EX slot.
	if not _has_valid_target() or source_type != "inventory" or upgrade is SlotUpgradeResource:
		return
	if not _target_accepts(upgrade):
		return
	var equipped: Array = target.get("upgrades")
	if equipped != null and equipped.size() >= max_slots:
		return
	if target.has_method("add_upgrade"):
		var accepted = target.add_upgrade(upgrade)
		if accepted == false:
			return
		if inventory:
			inventory.remove_upgrade_at(source_index)


func _resolve_target_max_slots() -> int:
	var t := _get_valid_target()
	if t == null:
		return default_max_slots
	if t.has_method("get_max_slots"):
		return int(t.get_max_slots())
	var target_slots = t.get("max_slots")
	return target_slots if target_slots is int else default_max_slots
## Caller: _on_inventory_slot_clicked(), _on_equipment_slot_dropped() (upgrade_panel.gd).
## Mutates: nothing. Prevents feeding a shield module to a turret (and vice versa).
func _target_accepts(upgrade: Resource) -> bool:
	var t := _get_valid_target()
	if t is ShieldPlugin:
		return upgrade is ShieldUpgradeResource
	return upgrade is TurretUpgradeResource
