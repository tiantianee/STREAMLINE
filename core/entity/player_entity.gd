extends EntityOrchestrator
class_name PlayerEntity
## Example entity extension. Attach to player scenes and override hooks as needed.


func _bind_entity() -> void:
	var health := get_component(HealthComponent) as HealthComponent
	if health == null:
		return
	health.died.connect(_on_player_died)


func _on_player_died() -> void:
	set_process(false)
	set_physics_process(false)
