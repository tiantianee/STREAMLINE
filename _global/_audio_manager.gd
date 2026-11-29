extends Node
class_name AudioManager

signal beat(beat_index: int)
signal bar(bar_index: int)

const SFX = {

#INSERT SFXs HERE

}

const POOL_SIZE := 32
const BUS_MUSIC := &"Music"
const BUS_SFX := &"SFX"

var bpm: float = 120.0
var beats_per_bar: int = 4

var _sfx_pool: Array[AudioStreamPlayer] = []
var _sfx_pool_busy: Array[bool] = []
var _sfx_loops: Dictionary = {}

var _music_a: AudioStreamPlayer
var _music_b: AudioStreamPlayer
var _active_music_slot: int = 0
var _beat_index: int = -1
var _bar_index: int = -1

var _pending_music: Dictionary = {}
var _pending_stop: Dictionary = {}
var _crossfade_tween: Tween

var _layers: Dictionary = {}
var _layer_tweens: Dictionary = {}


func _ready() -> void:
	for i in POOL_SIZE:
		var player := AudioStreamPlayer.new()
		player.name = "SfxPlayer_%d" % i
		player.bus = BUS_SFX
		player.finished.connect(_on_sfx_finished.bind(i))
		add_child(player)
		_sfx_pool.append(player)
		_sfx_pool_busy.append(false)

	_music_a = _create_music_player("MusicA")
	_music_b = _create_music_player("MusicB")



func _create_music_player(player_name: String) -> AudioStreamPlayer:
	var player := AudioStreamPlayer.new()
	player.name = player_name
	player.bus = BUS_MUSIC
	add_child(player)
	return player


func _process(_delta: float) -> void:
	var active_player := _get_active_music_player()
	# Fall back to any active layer player for the beat clock if no A/B music is playing
	if (active_player == null or not active_player.playing) and not _layers.is_empty():
		active_player = _layers.values()[0] as AudioStreamPlayer

	if active_player == null or not active_player.playing:
		return

	var beat_duration := 60.0 / bpm
	var position := active_player.get_playback_position()
	var current_beat := int(position / beat_duration)

	if current_beat <= _beat_index:
		return

	for new_beat in range(_beat_index + 1, current_beat + 1):
		_beat_index = new_beat
		beat.emit(_beat_index)
		if _beat_index % beats_per_bar == 0:
			_bar_index = _beat_index / beats_per_bar
			bar.emit(_bar_index)
			_on_bar_boundary()


func _on_bar_boundary() -> void:
	if not _pending_music.is_empty():
		_execute_music_transition()
	elif not _pending_stop.is_empty():
		_execute_music_stop()
	_flush_pending_layer_fades()


func _on_sfx_finished(index: int) -> void:
	_sfx_pool_busy[index] = false


func _resolve_stream(stream_or_key: Variant) -> AudioStream:
	if stream_or_key is StringName or stream_or_key is String:
		var key := StringName(stream_or_key)
		if key in SFX:
			return SFX[key]
		push_warning("AudioManager: unknown SFX key '%s'" % key)
		return null
	return stream_or_key as AudioStream


func _duplicate_looping_stream(stream: AudioStream) -> AudioStream:
	var copy := stream.duplicate()
	if copy is AudioStreamOggVorbis:
		copy.loop = true
	elif copy is AudioStreamWAV:
		copy.loop_mode = AudioStreamWAV.LOOP_FORWARD
	return copy


## Loops [stream] on [source] with 2D distance falloff (louder when listener is closer).
func attach_proximity_loop(
	source: Node2D,
	stream_or_key: Variant,
	max_distance := 200.0,
	volume_db := 0.0,
	attenuation: float = 1.0,) -> AudioStreamPlayer2D:
	var stream := _resolve_stream(stream_or_key)
	
	if stream == null:
		return null

	var player := AudioStreamPlayer2D.new()
	player.name = "ProximityLoop"
	player.bus = BUS_SFX
	player.stream = _duplicate_looping_stream(stream)
	player.max_distance = max_distance
	player.attenuation = attenuation
	player.volume_db = volume_db
	source.add_child(player)
	player.play()
	return player


func play_sfx(stream_or_key: Variant, volume_db := 0.0, pitch_scale := 1.0) -> void:
	var stream := _resolve_stream(stream_or_key)
	if stream == null:
		return

	for i in POOL_SIZE:
		if _sfx_pool_busy[i]:
			continue
		var player := _sfx_pool[i]
		player.stream = stream
		player.volume_db = volume_db
		player.pitch_scale = pitch_scale
		player.play()
		_sfx_pool_busy[i] = true
		return

	push_warning("AudioManager: SFX pool exhausted")


func play_sfx_loop(key: String, stream_or_key: Variant, volume_db := 0.0, pitch_scale := 1.0) -> void:
	var stream := _resolve_stream(stream_or_key)
	if stream == null:
		return

	if stream is AudioStreamOggVorbis:
		stream.loop = true
	elif stream is AudioStreamWAV:
		stream.loop_mode = AudioStreamWAV.LOOP_FORWARD

	var player: AudioStreamPlayer
	if key in _sfx_loops:
		player = _sfx_loops[key]
	else:
		player = AudioStreamPlayer.new()
		player.name = "SfxLoop_%s" % key
		player.bus = BUS_SFX
		add_child(player)
		_sfx_loops[key] = player

	if player.stream != stream:
		player.stream = stream
	player.volume_db = volume_db
	player.pitch_scale = pitch_scale
	if not player.playing:
		player.play()


func stop_sfx_loop(key: String) -> void:
	if key not in _sfx_loops:
		return
	var player: AudioStreamPlayer = _sfx_loops[key]
	player.stop()


func stop_all_sfx_loops() -> void:
	for key in _sfx_loops:
		var player: AudioStreamPlayer = _sfx_loops[key]
		if player and player.playing:
			player.stop()


func is_sfx_looping(key: String) -> bool:
	if key not in _sfx_loops:
		return false
	return _sfx_loops[key].playing

#MUSIC vvvvvvvvvvvvvvvvvvvvvvvvv


func play_music(stream: AudioStream, new_bpm: float, new_beats_per_bar := 4) -> void:
	_cancel_crossfade()
	_pending_music.clear()
	_pending_stop.clear()

	bpm = new_bpm
	beats_per_bar = maxi(new_beats_per_bar, 1)

	var active_player := _get_active_music_player()
	var inactive_player := _get_inactive_music_player()
	_stop_player(inactive_player)

	active_player.stream = stream
	active_player.volume_db = 0.0
	active_player.play()
	_reset_music_clock()


func queue_music(stream: AudioStream, new_bpm: float, new_beats_per_bar := 4, crossfade_sec := 1.0) -> void:
	var active_player := _get_active_music_player()
	if active_player == null or not active_player.playing:
		play_music(stream, new_bpm, new_beats_per_bar)
		return

	_pending_music = {
		"stream": stream,
		"bpm": new_bpm,
		"beats_per_bar": maxi(new_beats_per_bar, 1),
		"crossfade_sec": crossfade_sec,
	}
	_pending_stop.clear()


func stop_music(on_bar := true, fade_sec := 1.0) -> void:
	_pending_music.clear()
	if on_bar:
		_pending_stop = {"fade_sec": fade_sec}
	else:
		_pending_stop.clear()
		_fade_out_active_music(fade_sec)


func get_bar_index() -> int:
	return _bar_index


func get_beat_index() -> int:
	return _beat_index


func get_bars_until_next_boundary() -> float:
	if bpm <= 0.0:
		return 0.0
	var beat_duration := 60.0 / bpm
	var active_player := _get_active_music_player()
	if active_player == null or not active_player.playing:
		return 0.0

	var position := active_player.get_playback_position()
	var current_beat := position / beat_duration
	var next_bar_beat := (int(current_beat / beats_per_bar) + 1) * beats_per_bar
	return next_bar_beat * beat_duration - position


func _get_active_music_player() -> AudioStreamPlayer:
	return _music_a if _active_music_slot == 0 else _music_b


func _get_inactive_music_player() -> AudioStreamPlayer:
	return _music_b if _active_music_slot == 0 else _music_a


func _stop_player(player: AudioStreamPlayer) -> void:
	player.stop()
	player.volume_db = 0.0


func _reset_music_clock() -> void:
	_beat_index = -1
	_bar_index = -1


func _execute_music_transition() -> void:
	var data := _pending_music
	_pending_music = {}

	var stream: AudioStream = data["stream"]
	var new_bpm: float = data["bpm"]
	var new_beats_per_bar: int = data["beats_per_bar"]
	var crossfade_sec: float = data["crossfade_sec"]

	var outgoing := _get_active_music_player()
	var incoming := _get_inactive_music_player()

	bpm = new_bpm
	beats_per_bar = new_beats_per_bar

	incoming.stream = stream
	incoming.volume_db = -80.0
	incoming.play()

	_cancel_crossfade()
	_crossfade_tween = create_tween()
	_crossfade_tween.set_parallel(true)
	_crossfade_tween.tween_property(outgoing, "volume_db", -80.0, crossfade_sec)
	_crossfade_tween.tween_property(incoming, "volume_db", 0.0, crossfade_sec)
	_crossfade_tween.chain().tween_callback(func():
		_stop_player(outgoing)
		_active_music_slot = 1 - _active_music_slot
		_reset_music_clock()
	)


func _execute_music_stop() -> void:
	var fade_sec: float = _pending_stop.get("fade_sec", 1.0)
	_pending_stop = {}
	_fade_out_active_music(fade_sec)


func _fade_out_active_music(fade_sec: float) -> void:
	var active_player := _get_active_music_player()
	if not active_player.playing:
		_reset_music_clock()
		return

	_cancel_crossfade()
	_crossfade_tween = create_tween()
	_crossfade_tween.tween_property(active_player, "volume_db", -80.0, fade_sec)
	_crossfade_tween.tween_callback(func():
		_stop_player(active_player)
		_reset_music_clock()
	)


func _cancel_crossfade() -> void:
	if _crossfade_tween and _crossfade_tween.is_valid():
		_crossfade_tween.kill()
	_crossfade_tween = null


# ---------------------------------------------------------------------------
# Layered / Adaptive Music API
# ---------------------------------------------------------------------------
## Start a set of stems all synced together.
## stems: { "layer_name": AudioStream, ... }
## initial_volumes: { "layer_name": float (db) } — omitted layers default to -80 (silent)
## Returns immediately; all players are started at the same position.
func start_layers(stems: Dictionary, initial_volumes: Dictionary = {}, loop := true) -> void:
	stop_layers()
	for layer_name in stems:
		var stream: AudioStream = stems[layer_name]
		var copy := stream.duplicate()
		if copy is AudioStreamOggVorbis:
			copy.loop = loop
		elif copy is AudioStreamWAV:
			copy.loop_mode = AudioStreamWAV.LOOP_FORWARD if loop else AudioStreamWAV.LOOP_DISABLED
		var player := AudioStreamPlayer.new()
		player.name = "Layer_%s" % layer_name
		player.bus = BUS_MUSIC
		player.stream = copy
		player.volume_db = initial_volumes.get(layer_name, -80.0)
		add_child(player)
		_layers[layer_name] = player

	# Start all players on the same frame so they're sample-accurate
	for player in _layers.values():
		player.play()


## Fade a single layer to a target volume over fade_sec seconds.
## Immediate — bar-sync is handled by AdaptiveMusicController._on_bar.
func set_layer_volume(layer_name: String, target_db: float, fade_sec := 0.5, _on_bar := false) -> void:
	if layer_name not in _layers:
		push_warning("AudioManager: unknown layer '%s'" % layer_name)
		return
	_do_layer_fade(layer_name, target_db, fade_sec)


## Stop and free all layered players.
func stop_layers(fade_sec := 0.0) -> void:
	for layer_name in _layers:
		var player: AudioStreamPlayer = _layers[layer_name]
		if fade_sec > 0.0 and is_instance_valid(player):
			var tw := create_tween()
			tw.tween_property(player, "volume_db", -80.0, fade_sec)
			tw.tween_callback(player.queue_free)
		elif is_instance_valid(player):
			player.queue_free()
	_layers.clear()
	_layer_tweens.clear()
	_pending_layer_fades.clear()


func get_layer_volume(layer_name: String) -> float:
	if layer_name not in _layers:
		return -80.0
	return _layers[layer_name].volume_db


func _do_layer_fade(layer_name: String, target_db: float, fade_sec: float) -> void:
	var player: AudioStreamPlayer = _layers[layer_name]
	if not is_instance_valid(player):
		return
	# Kill any in-progress tween for this layer
	if layer_name in _layer_tweens and _layer_tweens[layer_name] and _layer_tweens[layer_name].is_valid():
		_layer_tweens[layer_name].kill()
	if fade_sec <= 0.0:
		player.volume_db = target_db
		return
	var tw := create_tween()
	tw.tween_property(player, "volume_db", target_db, fade_sec)
	_layer_tweens[layer_name] = tw


func _is_music_playing() -> bool:
	var p := _get_active_music_player()
	return p != null and p.playing


var _pending_layer_fades: Dictionary = {}


func _flush_pending_layer_fades() -> void:
	for layer_name in _pending_layer_fades:
		var data: Dictionary = _pending_layer_fades[layer_name]
		_do_layer_fade(layer_name, data["target_db"], data["fade_sec"])
	_pending_layer_fades.clear()
