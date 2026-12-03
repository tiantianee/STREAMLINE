class_name Hurtbox
extends Area2D
## Receives incoming hits and emits `damaged(amount)` for the owning entity to route.

signal damaged(amount: int)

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
