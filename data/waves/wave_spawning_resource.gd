class_name WaveSpawningResource extends Resource
## One wave's enemy composition: roster, weights and guaranteed minimum counts.
## Everything lives in this single resource; the parallel arrays are index-matched.

@export_group("Wave")
## Minimum number of enemies to spawn this wave.
@export var total_min: int = 4
## Maximum number of enemies to spawn this wave (guaranteed minimums can exceed it).
@export var total_max: int = 8
## Seconds between spawns this wave.
@export var spawn_interval: float = 1.6

@export_group("Weight")
## Enemy scenes for this wave. Index-matched with weights and actual_counts.
@export var enemy_scenes: Array[PackedScene] = []
## Relative chance per enemy. 0 = never picked by the weighted fill.
@export var weights: Array[float] = []

@export_group("Actual Count")
## 0 = no minimum, unlimited. n >= 1 = at least n, extras allowed. -1 = at most 1 (capped).
@export var actual_counts: Array[int] = []


## Caller: SpawnerHandler._build_spawn_queue() (core/wave/spawner_handler.gd).
## Mutates: nothing. Number of roster entries.
func get_entry_count() -> int:
	return enemy_scenes.size()


## Caller: SpawnerHandler._build_spawn_queue(), _pick_weighted_index().
## Mutates: nothing. Weight at index; 0 for missing, null or negative entries.
func get_weight(index: int) -> float:
	if index < 0 or index >= enemy_scenes.size() or enemy_scenes[index] == null:
		return 0.0
	var value: float = weights[index] if index < weights.size() else 0.0
	return maxf(value, 0.0)


## Caller: SpawnerHandler._build_spawn_queue() (core/wave/spawner_handler.gd).
## Mutates: nothing. Guaranteed minimum at index; 0 and -1 both resolve to 0.
func get_min_count(index: int) -> int:
	if index < 0 or index >= enemy_scenes.size() or enemy_scenes[index] == null:
		return 0
	var value: int = actual_counts[index] if index < actual_counts.size() else 0
	return maxi(value, 0)


## Caller: SpawnerHandler._can_add() (core/wave/spawner_handler.gd).
## Mutates: nothing. Max copies of entry i per wave; -1 means unlimited.
func get_max_count(index: int) -> int:
	if index < 0 or index >= enemy_scenes.size() or enemy_scenes[index] == null:
		return 0
	var value: int = actual_counts[index] if index < actual_counts.size() else 0
	return 1 if value == -1 else -1
