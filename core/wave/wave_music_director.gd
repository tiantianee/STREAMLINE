class_name WaveMusicDirector extends Node
## Plays the OST that matches the wave phase and swaps to the endless tracks from wave 17 on.

## Preparation ("chill") track - the file is assets/audio/ost/calm.mp3.
const PREP_TRACK: StringName = &"calm"
const BATTLE_TRACK: StringName = &"battle"
const SHOP_TRACK: StringName = &"shop"
## Endless variants (endless_chilll.mp3 / endless_wave.mp3).
const ENDLESS_PREP_TRACK: StringName = &"endless_chilll"
const ENDLESS_BATTLE_TRACK: StringName = &"endless_wave"

@export_group("Music")
## Crossfade duration between tracks, in seconds.
@export var fade_sec: float = 1.0
## Wave from which the endless tracks replace the normal ones.
@export var endless_wave: int = 17

var _wave_handler: WaveHandler = null


# Callers: Godot Engine (on node ready).
# Behavior & Mutations: Connects the wave state signal and starts the preparation track.
func _ready() -> void:
	if not SignalBus.wave_state_changed.is_connected(_on_wave_state_changed):
		SignalBus.wave_state_changed.connect(_on_wave_state_changed)
	_play_for_state(WaveHandler.State.PREP)


# Callers: Godot Engine (when node exits scene tree).
# Behavior & Mutations: Disconnects the wave state listener.
func _exit_tree() -> void:
	if SignalBus.wave_state_changed.is_connected(_on_wave_state_changed):
		SignalBus.wave_state_changed.disconnect(_on_wave_state_changed)


# Callers: SignalBus.wave_state_changed (core/wave/wave_handler.gd).
# Behavior & Mutations: Crossfades to the track matching the new phase.
func _on_wave_state_changed(state: int) -> void:
	_play_for_state(state)


# Callers: WaveMusicDirector._ready, WaveMusicDirector._on_wave_state_changed (core/wave/wave_music_director.gd).
# Behavior & Mutations: Resolves and crossfades to the phase's track via the AudioManager autoload.
func _play_for_state(state: int) -> void:
	var track: StringName
	match state:
		WaveHandler.State.BATTLE:
			track = ENDLESS_BATTLE_TRACK if _is_endless() else BATTLE_TRACK
		WaveHandler.State.SHOP:
			track = SHOP_TRACK
		_:
			track = ENDLESS_PREP_TRACK if _is_endless() else PREP_TRACK
	AudioManager.play_music(track, fade_sec)


# Callers: WaveMusicDirector._play_for_state (core/wave/wave_music_director.gd).
# Behavior & Mutations: Returns true once the current wave reached endless_wave; no state mutations.
func _is_endless() -> bool:
	if _wave_handler == null or not is_instance_valid(_wave_handler):
		_wave_handler = get_tree().get_first_node_in_group("wave_handler") as WaveHandler
	return _wave_handler != null and _wave_handler.wave >= endless_wave
