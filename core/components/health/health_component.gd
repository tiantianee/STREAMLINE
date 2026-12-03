extends EntityComponent
class_name HealthComponent
## Owns hit points and damage/heal events. Does not depend on combat or movement.


signal health_changed(current: int, max_health: int)
signal damaged(amount: int, current: int)
signal healed(amount: int, current: int)
signal died

@export var max_health: int = 100
@export var start_at_max: bool = true
@export var invulnerable: bool = false

var current_health: int = 0


func _ready() -> void:
	super._ready()
	current_health = max_health if start_at_max else current_health
	health_changed.emit(current_health, max_health)


func is_alive() -> bool:
	return current_health > 0


func apply_damage(amount: int) -> int:
	if amount <= 0 or not is_alive() or invulnerable:
		return 0

	var applied := mini(amount, current_health)
	current_health -= applied
	damaged.emit(applied, current_health)
	health_changed.emit(current_health, max_health)
	if current_health <= 0:
		died.emit()
	return applied


func heal(amount: int) -> int:
	if amount <= 0 or not is_alive():
		return 0

	var missing := max_health - current_health
	var applied := mini(amount, missing)
	current_health += applied
	healed.emit(applied, current_health)
	health_changed.emit(current_health, max_health)
	return applied


func reset_health(to_max: bool = true) -> void:
	current_health = max_health if to_max else current_health
	health_changed.emit(current_health, max_health)


func set_max_health(value: int, refill: bool = false) -> void:
	max_health = maxi(value, 1)
	if refill:
		current_health = max_health
	current_health = mini(current_health, max_health)
	health_changed.emit(current_health, max_health)
	
func get_current_health():
	return current_health
