class_name CurrencyComponent extends Node

@export var balance: float = 100
## Fraction of an enemy's max_health awarded as currency on kill (0.5 = 50%).
@export var enemy_kill_reward_ratio: float = 0.65


## Caller: Godot, when CurrencyComponent enters the scene tree.
## Mutates: connects SignalBus.enemy_died, object_sold and upgrade_sold.
func _ready() -> void:
	SignalBus.enemy_died.connect(_on_enemy_died)
	SignalBus.object_sold.connect(_on_object_sold)
	SignalBus.upgrade_sold.connect(_on_upgrade_sold)


## Caller: SignalBus.enemy_died (emitted by enemy.gd).
## Mutates: balance (via add_balance).
func _on_enemy_died(_enemy: Node, max_health: float) -> void:
	add_balance(max_health * enemy_kill_reward_ratio)


## Caller: SignalBus.object_sold (emitted by sell_component.gd).
## Mutates: balance (via add_balance).
func _on_object_sold(_object: Node, value: float, _returned_upgrades: Array) -> void:
	add_balance(value)


## Caller: SignalBus.upgrade_sold (emitted by upgrade_sell_component.gd).
## Mutates: balance (via add_balance).
func _on_upgrade_sold(_upgrade: Resource, value: float) -> void:
	add_balance(value)


## Caller: _on_enemy_died(), _on_object_sold(), _on_upgrade_sold(), wave end logic.
## Mutates: balance; emits SignalBus.balance_changed.
func add_balance(amount):
	balance += amount
	SignalBus.balance_changed.emit(balance)
	return balance


## Caller: shop purchases (shop_ui.gd).
## Mutates: balance; emits SignalBus.balance_changed. Returns an error string if funds are short.
func reduce_balance(amount):
	if(amount > balance):
		return "Balance will go beyond 0"
	balance -= amount
	SignalBus.balance_changed.emit(balance)
	return balance
