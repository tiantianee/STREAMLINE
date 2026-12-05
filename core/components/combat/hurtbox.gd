class_name Hurtbox
extends Area2D
## Receives incoming hits and emits `damaged(amount)` for the owning entity to route.

signal damaged(amount: int)
signal dot_received(effect_id: StringName, tick_damage: int, tick_interval: float, duration: float)

@export var active: bool = true:
	set(value):
		active = value
		set_deferred(&"monitorable", active)


func _ready() -> void:
	monitoring = false
	monitorable = active


func set_active(value: bool) -> void:
	active = value


func receive_hit(amount: int) -> void:
	if not active or amount <= 0:
		return
	damaged.emit(amount)


func apply_dot(effect_id: StringName, tick_damage: int, tick_interval: float, duration: float) -> void:
	if not active or tick_damage <= 0 or duration <= 0.0:
		return
	dot_received.emit(effect_id, tick_damage, tick_interval, duration)
