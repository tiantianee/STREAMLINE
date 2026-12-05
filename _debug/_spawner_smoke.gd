extends SceneTree

# Temporary headless smoke test for spawner composition. Deleted after verification.

func _count(queue: Array) -> Dictionary:
	var result: Dictionary = {}
	for scene in queue:
		result[scene] = int(result.get(scene, 0)) + 1
	return result


func _total(counts: Dictionary) -> int:
	var total: int = 0
	for value in counts.values():
		total += int(value)
	return total


func _initialize() -> void:
	var enemy: PackedScene = load("res://scenes/enemy/enemy_basic_chase.tscn")
	var other: PackedScene = load("res://scenes/plugins_turrets/basic_turret.tscn")
	var third: PackedScene = load("res://scenes/plugins_turrets/shield_plugin.tscn")

	var cfg := WaveSpawningResource.new()
	cfg.total_min = 10
	cfg.total_max = 10
	cfg.enemy_scenes.append(enemy)
	cfg.enemy_scenes.append(other)
	cfg.enemy_scenes.append(third)
	cfg.weights.append(1.0)
	cfg.weights.append(0.0)
	cfg.weights.append(0.0)
	cfg.actual_counts.append(-1)
	cfg.actual_counts.append(1)
	cfg.actual_counts.append(0)

	var handler := SpawnerHandler.new()
	handler.enemy_scene = enemy
	handler.wave_table.append(cfg)

	var counts := _count(handler._build_spawn_queue(1))
	print("SMOKE size=", _total(counts),
		" enemy=", int(counts.get(enemy, 0)),
		" guaranteed=", int(counts.get(other, 0)),
		" never=", int(counts.get(third, 0)))

	# Guaranteed minimums must win over a smaller rolled total.
	cfg.total_min = 0
	cfg.total_max = 0
	cfg.actual_counts[1] = 3
	counts = _count(handler._build_spawn_queue(1))
	print("SMOKE guarantee_size=", _total(counts),
		" guaranteed=", int(counts.get(other, 0)))

	# Legacy fallback with no wave table.
	var legacy := SpawnerHandler.new()
	legacy.enemy_scene = enemy
	legacy.base_enemy_count = 5
	print("SMOKE legacy_size=", legacy._build_spawn_queue(3).size())
	quit()
