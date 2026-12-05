class_name Hurtbox
extends Area2D
## Receives incoming hits and emits `damaged(amount)` for the owning entity to route.

signal damaged(amount: int)
signal dot_received(effect_id: StringName, tick_damage: int, tick_interval: float, duration: float)

const MAX_ARMOR_REDUCTION: float = 0.95

@export_range(0.0, 0.95, 0.01) var armor_reduction: float = 0.0
@export var active: bool = true:
	set(value):
		active = value
		set_deferred(&"monitorable", active)


func _ready() -> void:
	monitoring = false
	monitorable = active


func set_active(value: bool) -> void:
	active = value


func set_armor_reduction(value: float) -> void:
	armor_reduction = clampf(value, 0.0, MAX_ARMOR_REDUCTION)


func receive_hit(amount: int) -> void:
	if not active or amount <= 0:
		return
	var final_damage := amount
	if armor_reduction > 0.0:
		final_damage = maxi(1, int(roundf(float(amount) * (1.0 - armor_reduction))))
	damaged.emit(final_damage)


func apply_dot(effect_id: StringName, tick_damage: int, tick_interval: float, duration: float) -> void:
	if not active or tick_damage <= 0 or duration <= 0.0:
		return
	dot_received.emit(effect_id, tick_damage, tick_interval, duration)
