class_name ProjectileComponent
extends Node2D
## Manages fire cooldown and spawns projectiles using a FirePatternStrategy.

signal fired

@export var projectile_scene: PackedScene
@export var fire_pattern: FirePatternStrategy
@export var fire_interval: float = 1.0
@export var damage: int = 10
@export var projectile_speed: float = 220.0
@export var fire_immediately: bool = true

var _target: Node2D = null
var _timer: Timer = null
var _interval_multiplier: float = 1.0


func _ready() -> void:
	_timer = Timer.new()
	_timer.one_shot = false
	_timer.wait_time = fire_interval * _interval_multiplier
	_timer.timeout.connect(_fire)
	add_child(_timer)


func set_interval_multiplier(multiplier: float) -> void:
	_interval_multiplier = maxf(multiplier, 0.1)
	if _timer != null:
		_timer.wait_time = fire_interval * _interval_multiplier


func start_firing(target: Node2D) -> void:
	_target = target
	if fire_immediately and _timer.is_stopped():
		call_deferred(&"_fire")
	if _timer.is_stopped():
		_timer.start(fire_interval * _interval_multiplier)


func stop_firing() -> void:
	_target = null
	if _timer != null:
		_timer.stop()


func _fire() -> void:
	if _target == null or not is_instance_valid(_target):
		stop_firing()
		return
	if projectile_scene == null or fire_pattern == null:
		return

	var spawn_parent: Node = get_tree().current_scene
	if spawn_parent == null:
		return

	var directions := fire_pattern.compute_directions(global_position, _target.global_position)
	for dir: Vector2 in directions:
		var proj := projectile_scene.instantiate() as Projectile
		spawn_parent.add_child(proj)
		proj.global_position = global_position
		proj.launch(dir, projectile_speed, damage)
	AudioManager.play_sfx(&"laser", 0.0, randf_range(0.9, 1.1))
	fired.emit()
