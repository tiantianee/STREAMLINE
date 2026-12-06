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

@export_group("Wave Composition")
## Optional per-wave composition table. Index 0 = wave 1; the last entry repeats.
## Leave empty to keep the legacy count formula below.
@export var wave_table: Array[WaveSpawningResource] = []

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
## Scenes left to spawn this wave, already rolled from wave_table.
var _spawn_queue: Array[PackedScene] = []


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


## Caller: SignalBus.wave_started (core/wave/wave_handler.gd).
## Mutates: _current_wave, _spawn_queue, _pending_spawns, _alive_enemies; starts the spawn timer.
func _on_wave_started(wave: int) -> void:
	_current_wave = wave
	_alive_enemies = 0
	_spawn_queue = _build_spawn_queue(wave)
	_pending_spawns = _spawn_queue.size()

	var interval := _get_spawn_interval(wave)
	_spawn_timer.start(interval)
	if _pending_spawns > 0:
		_spawn_one()
	else:
		_spawn_timer.stop()
		_try_finish_wave()


## Caller: _on_wave_started().
## Mutates: nothing. Returns the rolled spawn queue for this wave (guaranteed counts + weighted fill).
func _build_spawn_queue(wave: int) -> Array[PackedScene]:
	var queue: Array[PackedScene] = []
	var config := _get_wave_config(wave)
	if config == null:
		# Legacy fallback: one enemy type, count grows every wave.
		var legacy_count := maxi(base_enemy_count + (wave - 1) * enemies_per_wave, 0)
		for i in range(legacy_count):
			queue.append(enemy_scene)
		return queue

	# 1. Guaranteed minimums first, so a bad roll can never starve them.
	var counts: Array[int] = []
	var min_total: int = 0
	var weight_total: float = 0.0
	for i in range(config.get_entry_count()):
		var min_count := config.get_min_count(i)
		counts.append(min_count)
		min_total += min_count
		weight_total += config.get_weight(i)

	# 2. Fill up to the rolled total by weight (positive actual counts can still get extras).
	var total := maxi(randi_range(config.total_min, config.total_max), min_total)
	var placed := min_total
	while placed < total and weight_total > 0.0:
		var picked := _pick_weighted_index(config, weight_total)
		if picked < 0:
			break
		counts[picked] += 1
		placed += 1

	# 3. Expand counts into scenes and randomize the spawn order.
	for i in range(config.get_entry_count()):
		for n in range(counts[i]):
			queue.append(config.enemy_scenes[i])
	queue.shuffle()
	return queue


## Caller: _build_spawn_queue().
## Mutates: nothing. Returns a weighted index, or -1 when no entry has weight.
func _pick_weighted_index(config: WaveSpawningResource, weight_total: float) -> int:
	var roll := randf() * weight_total
	for i in range(config.get_entry_count()):
		var weight := config.get_weight(i)
		if weight <= 0.0:
			continue
		roll -= weight
		if roll <= 0.0:
			return i
	# Float rounding fallback: use the last weighted entry.
	for i in range(config.get_entry_count() - 1, -1, -1):
		if config.get_weight(i) > 0.0:
			return i
	return -1


## Caller: _build_spawn_queue(), _get_spawn_interval().
## Mutates: nothing. Config for this wave; the last table entry repeats for later waves.
func _get_wave_config(wave: int) -> WaveSpawningResource:
	if wave_table.is_empty():
		return null
	return wave_table[clampi(wave - 1, 0, wave_table.size() - 1)]


## Caller: _on_wave_started().
## Mutates: nothing. Uses the config's interval, else the legacy scaling formula.
func _get_spawn_interval(wave: int) -> float:
	var config := _get_wave_config(wave)
	if config != null:
		return maxf(config.spawn_interval, 0.05)
	return maxf(base_spawn_interval - float(wave - 1) * 0.1, min_spawn_interval)


## Caller: _spawn_timer.timeout (repeating), _on_wave_started() (first spawn).
## Mutates: _spawn_queue, _pending_spawns, _alive_enemies; spawns one scaled enemy.
func _spawn_one() -> void:
	if _spawn_queue.is_empty():
		_pending_spawns = 0
		_spawn_timer.stop()
		_try_finish_wave()
		return

	var core_target := _find_core_target()
	if core_target == null:
		_spawn_timer.stop()
		return

	var scene: PackedScene = _spawn_queue.pop_front()
	if scene == null:
		scene = enemy_scene
	var enemy := scene.instantiate() as Enemy
	spawn_parent.add_child(enemy)
	enemy.global_position = _pick_off_arena_spawn_pos()

	var scaled_hp := roundi(base_enemy_hp * pow(hp_growth, _current_wave - 1))
	var scaled_dmg := roundi(base_enemy_damage * pow(damage_growth, _current_wave - 1))
	enemy.health.set_max_health(scaled_hp, true)
	if enemy.projectile:
		enemy.projectile.damage = scaled_dmg
	enemy.set_primary_target(core_target)
	enemy.died.connect(_on_enemy_died)

	_pending_spawns = _spawn_queue.size()
	_alive_enemies += 1
	enemy_count_changed.emit(_alive_enemies, _pending_spawns)

	if _pending_spawns <= 0:
		_spawn_timer.stop()


## Caller: Enemy.died (connected in _spawn_one()).
## Mutates: _alive_enemies; awards kill coins, updates the HUD count, then checks wave completion.
func _on_enemy_died(_enemy: Enemy) -> void:
	_alive_enemies = maxi(_alive_enemies - 1, 0)
	var kill_reward := roundf(base_coin_per_kill * pow(1.18, _current_wave - 1))
	currency.add_balance(kill_reward)
	enemy_count_changed.emit(_alive_enemies, _pending_spawns)
	_try_finish_wave()


## Caller: _on_enemy_died(), _spawn_one() when the queue is empty.
## Mutates: currency (wave bonus); asks WaveHandler to end the wave once nothing is left.
func _try_finish_wave() -> void:
	if _alive_enemies > 0 or _pending_spawns > 0:
		return
	if wave_handler.state != WaveHandler.State.BATTLE:
		return
	var bonus := roundf(base_wave_bonus * pow(1.22, _current_wave - 1))
	currency.add_balance(bonus)
	wave_handler.end_wave()


## Caller: SignalBus.core_died (core.gd).
## Mutates: _spawn_timer (stopped), _pending_spawns, _spawn_queue.
func _on_core_died(is_main: bool, _max_health: int) -> void:
	if is_main:
		_spawn_timer.stop()
		_pending_spawns = 0
		_spawn_queue.clear()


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
