class_name Health extends Node
## Lightweight HP component for Terminal nodes.
## Uses float hp to match TerminalData.max_health type.

signal changed(current: float, maximum: float)
signal died

@export var max_hp: float = 100.0

var hp: float = 0.0

func _ready() -> void:
	hp = max_hp
	changed.emit(hp, max_hp)

func setup(maximum: float) -> void:
	max_hp = maximum
	hp = max_hp
	changed.emit(hp, max_hp)

func damage(amount: float) -> void:
	if amount <= 0.0:
		return
	hp = maxf(hp - amount, 0.0)
	changed.emit(hp, max_hp)
	if hp <= 0.0:
		died.emit()

func heal(amount: float) -> void:
	if amount <= 0.0:
		return
	hp = minf(hp + amount, max_hp)
	changed.emit(hp, max_hp)

func is_alive() -> bool:
	return hp > 0.0
	
func get_current_health():
	return hp
