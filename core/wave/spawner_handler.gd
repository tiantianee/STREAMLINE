class_name SpawnerHandler
extends Node
## Spawns scaled enemy waves on PlayArea edges, awards kill/wave coins, and ends cleared waves.

signal enemy_count_changed(alive: int, pending: int)

@export var wave_handler: WaveHandler
@export var play_area: PlayArea
@export var grid_world: GridWorld
@export var currency: CurrencyComponent
@export var spawn_parent: Node
@export var enemy_scene: PackedScene = preload("res://scenes/enemy/enemy_basic_chase.tscn")

@export_group("Wave Scaling")
@export var base_enemy_count: int = 4
@export var enemies_per_wave: int = 2
@export var base_spawn_interval: float = 1.6
@export var min_spawn_interval: float = 0.35
@export var base_enemy_hp: float = 24.0
@export var hp_growth: float = 1.22
@export var base_enemy_damage: float = 4.0
@export var damage_growth: float = 1.12
@export var base_coin_per_kill: float = 10.0
@export var base_wave_bonus: float = 25.0

var _spawn_timer: Timer = null
var _current_wave: int = 0
var _pending_spawns: int = 0
var _alive_enemies: int = 0
var _valid: bool = false


func _ready() -> void:
	_valid = wave_handler != null and play_area != null and grid_world != null and currency != null and spawn_parent != null and enemy_scene != null
	if not _valid:
		push_error("SpawnerHandler: Missing required export reference; spawning disabled.")
		return

	_spawn_timer = Timer.new()
	_spawn_timer.one_shot = false
	_spawn_timer.timeout.connect(_spawn_one)
	add_child(_spawn_timer)

	SignalBus.wave_started.connect(_on_wave_started)
	SignalBus.core_died.connect(_on_core_died)


func _exit_tree() -> void:
	if SignalBus.wave_started.is_connected(_on_wave_started):
		SignalBus.wave_started.disconnect(_on_wave_started)
	if SignalBus.core_died.is_connected(_on_core_died):
		SignalBus.core_died.disconnect(_on_core_died)


func _on_wave_started(wave: int) -> void:
	_current_wave = wave
	_pending_spawns = base_enemy_count + (wave - 1) * enemies_per_wave
	_alive_enemies = 0

	var interval := maxf(base_spawn_interval - float(wave - 1) * 0.1, min_spawn_interval)
	_spawn_timer.start(interval)
	_spawn_one()


func _spawn_one() -> void:
	if _pending_spawns <= 0:
		_spawn_timer.stop()
		return

	var core_target := _find_core_target()
	if core_target == null:
		_spawn_timer.stop()
		return

	var enemy := enemy_scene.instantiate() as Enemy
	spawn_parent.add_child(enemy)
	enemy.global_position = _pick_off_arena_spawn_pos()

	var scaled_hp := roundi(base_enemy_hp * pow(hp_growth, _current_wave - 1))
	var scaled_dmg := roundi(base_enemy_damage * pow(damage_growth, _current_wave - 1))
	enemy.health.set_max_health(scaled_hp, true)
	enemy.projectile.damage = scaled_dmg
	enemy.set_primary_target(core_target)
	enemy.died.connect(_on_enemy_died)

	_pending_spawns -= 1
	_alive_enemies += 1
	enemy_count_changed.emit(_alive_enemies, _pending_spawns)

	if _pending_spawns <= 0:
		_spawn_timer.stop()


func _on_enemy_died(_enemy: Enemy) -> void:
	_alive_enemies = maxi(_alive_enemies - 1, 0)
	var kill_reward := roundf(base_coin_per_kill * pow(1.18, _current_wave - 1))
	currency.add_balance(kill_reward)
	enemy_count_changed.emit(_alive_enemies, _pending_spawns)

	if _alive_enemies <= 0 and _pending_spawns <= 0:
		var bonus := roundf(base_wave_bonus * pow(1.22, _current_wave - 1))
		currency.add_balance(bonus)
		wave_handler.end_wave()


func _on_core_died(is_main: bool, _max_health: int) -> void:
	if is_main:
		_spawn_timer.stop()
		_pending_spawns = 0


func _pick_off_arena_spawn_pos() -> Vector2:
	var pad := 2
	var min_x := -pad
	var max_x := grid_world.cell_x_amount - 1 + pad
	var min_y := -pad
	var max_y := grid_world.cell_y_amount - 1 + pad

	var cell := Vector2i.ZERO
	match randi_range(0, 3):
		0:
			cell = Vector2i(randi_range(min_x, max_x), min_y)
		1:
			cell = Vector2i(max_x, randi_range(min_y, max_y))
		2:
			cell = Vector2i(randi_range(min_x, max_x), max_y)
		_:
			cell = Vector2i(min_x, randi_range(min_y, max_y))
	return grid_world.grid_to_world_center(cell)


func _find_core_target() -> TargetableComponent:
	var core := get_tree().get_first_node_in_group("main_core")
	if core == null:
		return null
	return core.get_node_or_null("TargetableComponent") as TargetableComponent
