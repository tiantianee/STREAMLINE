extends Node
## Global event bus for decoupled cross-system communication.
## Use typed signals for core game events; use publish/subscribe for ad-hoc extension.


#region Entity
signal entity_ready(entity: Node)
signal entity_died(entity: Node)
signal entity_damaged(entity: Node, amount: int, source: Node)
signal entity_healed(entity: Node, amount: int)
signal health_changed(entity: Node, current: int, maximum: int)
#endregion

#region Player
signal player_spawned(player: Node)
signal player_died(player: Node)
#endregion

#region Game Flow
signal game_paused
signal game_resumed
signal level_started(level_id: StringName)
signal level_completed(level_id: StringName)
#endregion

#region Enemy
## Emitted when an Enemy dies; carries the enemy node and its max_health for currency/wave rewards.
signal enemy_died(enemy: Node, max_health: float)
#endregion

#region Interaction
signal interact_pressed
signal interactable_focused(interactable: Node)
signal interactable_unfocused(interactable: Node)
#endregion

#region Plugins and Turrets
signal turret_upgrades_changed(turret: Node)
#endregion

#region Shield
signal shield_coverage_changed(plugin: Node, provider: Node, covered: bool)
signal shield_hp_changed(provider: Node, current_hp: float, max_hp: float)
signal shield_depleted(provider: Node)
signal shield_restored(provider: Node)
#endregion

#region Upgrade
signal upgradable_clicked(target: Node)
signal upgrade_panel_toggled(is_open: bool, target: Node)
## Emitted when the Upgrade Inventory sidebar is opened or closed.
signal upgrade_inventory_toggled(is_open: bool)
#endregion

#region Shop System
signal shop_item_selected(purchasable: PurchasableResource)
signal shop_buy_requested(purchasable: PurchasableResource)
signal shop_opened
signal shop_closed
signal shop_item_purchased(purchasable: PurchasableResource)
#endregion

#region Economy
## Emitted by SellComponent when a placed object is sold; carries the refund and the upgrades it had equipped.
signal object_sold(object: Node, value: float, returned_upgrades: Array)
## Emitted when an upgrade is sold from the inventory; carries the refund.
signal upgrade_sold(upgrade: Resource, value: float)
## Emitted by CurrencyComponent whenever the balance changes.
signal balance_changed(balance: float)
#endregion

#region Waves
signal wave_started(wave: int)
signal wave_ended(wave: int)
signal wave_state_changed(state: int)
#endregion

#region Cores
signal core_died(is_main: bool, max_health: int)
## Emitted when the main core loses HP (from any damage source).
signal core_damaged(amount: int)
#endregion

#region Inventory
signal card_pressed(item: Resource)
signal inventory_changed
#endregion

#region Power
signal grid_connection_changed(cell: Vector2i)
signal grid_expanded(new_size: Vector2i)
## Emitted by PowerSupplyComponent when its source voltage changes.
signal power_supply_voltage_changed(supply: Node, voltage: float)
## Emitted by PowerUserComponent after each solve (powered state + live V/I/P).
signal power_user_changed(user: Node, is_powered: bool, voltage: float, current: float, power: float)
## Emitted by PowerPassingComponent when a switch/conduit opens or closes.
signal power_passing_changed(passing: Node)
## Emitted by PowerPassingComponent when the solver assigns a new node voltage.
signal power_node_voltage_changed(passing: Node, voltage: float)
#endregion

#region Dynamic Events
signal dynamic_event(event_name: StringName, payload: Dictionary)
#endregion

var _dynamic_handlers: Dictionary = {}


func publish(event_name: StringName, payload: Dictionary = {}) -> void:
	dynamic_event.emit(event_name, payload)
	if not _dynamic_handlers.has(event_name):
		return
	for handler: Callable in _dynamic_handlers[event_name]:
		if handler.is_valid():
			handler.call(payload)


func subscribe(event_name: StringName, handler: Callable) -> void:
	if not _dynamic_handlers.has(event_name):
		_dynamic_handlers[event_name] = []
	var handlers: Array = _dynamic_handlers[event_name]
	if handlers.has(handler):
		return
	handlers.append(handler)


func unsubscribe(event_name: StringName, handler: Callable) -> void:
	if not _dynamic_handlers.has(event_name):
		return
	var handlers: Array = _dynamic_handlers[event_name]
	handlers.erase(handler)
	if handlers.is_empty():
		_dynamic_handlers.erase(event_name)


func unsubscribe_all(event_name: StringName) -> void:
	_dynamic_handlers.erase(event_name)


func has_subscribers(event_name: StringName) -> bool:
	return _dynamic_handlers.has(event_name) and not _dynamic_handlers[event_name].is_empty()


func clear_all_dynamic_handlers() -> void:
	_dynamic_handlers.clear()
