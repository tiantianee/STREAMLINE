class_name Projectile
extends Area2D
## Travels in a straight line and damages the first active Hurtbox it intersects.

signal hit(hurtbox: Hurtbox)

@export var lifetime: float = 3.0

var _direction: Vector2 = Vector2.RIGHT
var _speed: float = 220.0
var _damage: int = 10
var _age: float = 0.0
var _consumed: bool = false


func _ready() -> void:
	area_entered.connect(_on_area_entered)


func launch(direction: Vector2, speed: float, damage: int) -> void:
	_direction = direction.normalized()
	_speed = speed
	_damage = damage
	rotation = _direction.angle()


func _physics_process(delta: float) -> void:
	global_position += _direction * _speed * delta
	_age += delta
	if _age >= lifetime:
		queue_free()


func _on_area_entered(area: Area2D) -> void:
	if _consumed or not (area is Hurtbox):
		return
	var hurtbox := area as Hurtbox
	if not hurtbox.active:
		return
	_consumed = true
	hurtbox.receive_hit(_damage)
	hit.emit(hurtbox)
	queue_free()
