class_name UpgradeInventory extends Node
## Stores available (unequipped) upgrade resources for the player.
## Can be used as an Autoload or a shared node in the scene tree.

signal inventory_changed

## Upgrades currently available to be plugged into any upgradable object.
## Typed as Resource so both TurretUpgradeResource and ShieldUpgradeResource fit.
## Seed this in the Inspector for testing, or populate via the Shop later.
@export var available_upgrades: Array[PluginUpgradeResource] = []


## Caller: Godot, when the node enters the scene tree.
## Mutates: connects SignalBus.object_sold so sold objects return their upgrades here.
func _ready() -> void:
	SignalBus.object_sold.connect(_on_object_sold)


## Caller: SignalBus.object_sold (emitted by sell_component.gd).
## Mutates: available_upgrades (appends every returned upgrade).
func _on_object_sold(_object: Node, _value: float, returned_upgrades: Array) -> void:
	for upgrade in returned_upgrades:
		add_upgrade(upgrade)


## Adds an upgrade to the inventory and notifies listeners.
func add_upgrade(upgrade: PluginUpgradeResource) -> void:
	if not upgrade:
		return
	available_upgrades.append(upgrade)
	inventory_changed.emit()


## Removes the first matching upgrade from the inventory and notifies listeners.
func remove_upgrade(upgrade: PluginUpgradeResource) -> bool:
	var idx := available_upgrades.find(upgrade)
	if idx == -1:
		return false
	available_upgrades.remove_at(idx)
	inventory_changed.emit()
	return true


## Removes an upgrade at a specific index and notifies listeners.
func remove_upgrade_at(index: int) -> PluginUpgradeResource:
	if index < 0 or index >= available_upgrades.size():
		return null
	var removed := available_upgrades[index]
	available_upgrades.remove_at(index)
	inventory_changed.emit()
	return removed
