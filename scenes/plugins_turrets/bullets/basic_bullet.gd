class_name Bullet extends Area2D
## Base projectile fired by BasicTurret. Moves in a straight line and cleans itself up on hit or timeout.

signal hit_hurtbox(hurtbox: Hurtbox, shot_context: ShotContext)

@export var speed: float = 400.0
@export var lifetime: float = 3.0

var damage: float = 1.0
var direction: Vector2 = Vector2.UP
var shot_context: ShotContext = null

## Internal stopwatch tracking how many seconds this bullet has existed since spawning.
var _age: float = 0.0
var _consumed: bool = false


func _ready() -> void:
	area_entered.connect(_on_hit)


## Initializes the bullet right after BasicTurret spawns it.
func setup(p_damage: float, p_direction: Vector2, p_shot_context: ShotContext = null) -> void:
	damage = p_damage
	direction = p_direction.normalized()
	shot_context = p_shot_context
	rotation = direction.angle() + PI / 2.0


func _process(delta: float) -> void:
	position += direction * speed * delta

	_age += delta
	if _age >= lifetime:
		queue_free()


func _on_hit(target: Node) -> void:
	if _consumed or target is Bullet:
		return

	if target is Hurtbox:
		var hurtbox := target as Hurtbox
		if not hurtbox.active:
			return
		_consumed = true
		var dmg_int := int(roundf(damage))
		if dmg_int > 0:
			hurtbox.receive_hit(dmg_int)
		hit_hurtbox.emit(hurtbox, shot_context)
		queue_free()
