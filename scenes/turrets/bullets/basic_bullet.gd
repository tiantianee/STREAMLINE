class_name Bullet extends Area2D
## Base projectile fired by BasicTurret. Moves in a straight line and cleans itself up on hit or timeout.

@export var speed: float = 400.0
@export var lifetime: float = 3.0

var damage: float = 1.0
var direction: Vector2 = Vector2.UP

## Internal stopwatch tracking how many seconds this bullet has existed since spawning.
var _age: float = 0.0


func _ready() -> void:
	# IMPORTANT NOTE: Signal connections below rely on _on_hit, which is a placeholder.
	# MAY BE CHANGED LATER. DO NOT RELY ON THIS FUNCTION.
	area_entered.connect(_on_hit)
	body_entered.connect(_on_hit)


## Initializes the bullet right after BasicTurret spawns it:
## 1. Stores how much damage this specific shot carries (base damage + turret upgrades).
## 2. Normalizes p_direction (sets length to 1.0) so diagonal shots move at the exact same speed as straight shots.
## 3. Rotates the bullet's sprite to face the movement direction (+ PI/2 offsets Godot's 0-radian Right default to match an UP-facing sprite).
func setup(p_damage: float, p_direction: Vector2) -> void:
	damage = p_damage
	direction = p_direction.normalized()
	rotation = direction.angle() + PI / 2.0


func _process(delta: float) -> void:
	position += direction * speed * delta

	_age += delta
	if _age >= lifetime:
		queue_free()


## IMPORTANT NOTE: THIS FUNCTION IS AN ASSUMED PLACEHOLDER (health.gd and enemy collision setup have not been verified yet).
## MAY BE CHANGED LATER. DO NOT RELY ON THIS FUNCTION.
func _on_hit(target: Node) -> void:
	# Ignore other bullets
	if target is Bullet:
		return

	# Look for a Health node on the hit object or its parent
	var health := target.get_node_or_null("Health")
	if not health and target.get_parent():
		health = target.get_parent().get_node_or_null("Health")

	# Assumes Health has a take_damage() method — will be updated once health.gd is shared.
	if health and health.has_method("take_damage"):
		health.take_damage(damage)
		queue_free()
