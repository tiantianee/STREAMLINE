class_name StatusEffectComponent
extends Node
## Manages timed DoT effects (refreshed by effect_id) and active fire-rate slow modifiers.

signal dot_tick(damage: int)
signal fire_rate_multiplier_changed(multiplier: float)

const MAX_INTERVAL_MULTIPLIER: float = 3.0

## Maps effect_id -> { "damage": int, "interval": float, "remaining": float, "elapsed": float }
var _dots: Dictionary = {}
## Maps source_id -> interval_multiplier
var _fire_rate_mods: Dictionary = {}


func _ready() -> void:
	set_process(false)


func apply_dot(effect_id: StringName, tick_damage: int, tick_interval: float, duration: float) -> void:
	if tick_damage <= 0 or tick_interval <= 0.0 or duration <= 0.0:
		return
	if _dots.has(effect_id):
		var entry: Dictionary = _dots[effect_id]
		entry["damage"] = tick_damage
		entry["interval"] = tick_interval
		entry["remaining"] = duration
	else:
		_dots[effect_id] = {
			"damage": tick_damage,
			"interval": tick_interval,
			"remaining": duration,
			"elapsed": 0.0,
		}
	set_process(true)


func set_fire_rate_modifier(source_id: int, multiplier: float) -> void:
	if is_equal_approx(multiplier, 1.0) or multiplier <= 0.0:
		_fire_rate_mods.erase(source_id)
	else:
		_fire_rate_mods[source_id] = multiplier

	var combined := 1.0
	for mod: float in _fire_rate_mods.values():
		combined *= mod
	fire_rate_multiplier_changed.emit(clampf(combined, 0.1, MAX_INTERVAL_MULTIPLIER))


func _process(delta: float) -> void:
	var expired: Array[StringName] = []
	for effect_id: StringName in _dots.keys():
		var entry: Dictionary = _dots[effect_id]
		entry["remaining"] = float(entry["remaining"]) - delta
		entry["elapsed"] = float(entry["elapsed"]) + delta

		var interval: float = float(entry["interval"])
		while float(entry["elapsed"]) >= interval:
			entry["elapsed"] = float(entry["elapsed"]) - interval
			dot_tick.emit(int(entry["damage"]))

		if float(entry["remaining"]) <= 0.0:
			expired.append(effect_id)

	for effect_id: StringName in expired:
		_dots.erase(effect_id)

	if _dots.is_empty():
		set_process(false)
