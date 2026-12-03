class_name HuntComponent
extends EntityComponent
## Moves the owning CharacterBody2D toward a target using HuntStrategy and stops at stop_distance.

signal arrived

@export var speed: float = 80.0
@export var stop_distance: float = 20.0
@export var strategy: HuntStrategy

var _target: Node2D = null
var _moving: bool = false
var _has_arrived: bool = false


func set_target(target: Node2D) -> void:
	_target = target
	_has_arrived = false
	_moving = target != null


func stop() -> void:
	_moving = false
	if _entity != null:
		_entity.velocity = Vector2.ZERO


func resume() -> void:
	_has_arrived = false
	_moving = _target != null


func _physics_process(_delta: float) -> void:
	if _entity == null:
		return
	if not _moving or _target == null or not is_instance_valid(_target) or strategy == null:
		_entity.velocity = Vector2.ZERO
		return

	var vel := strategy.compute_velocity(
		_entity.global_position,
		_target.global_position,
		speed,
		stop_distance
	)
	_entity.velocity = vel
	if vel == Vector2.ZERO:
		if not _has_arrived:
			_has_arrived = true
			arrived.emit()
		return

	_has_arrived = false
	_entity.move_and_slide()
