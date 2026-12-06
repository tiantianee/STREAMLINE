class_name WaveHandler extends Node
## Tracks the current wave and phase state, broadcasting transitions via SignalBus.

@export var shop_component: ShopUI
@export_group("Debug")
## Wave that F9 jumps to. F10 skips to the next wave.
@export var debug_target_wave: int = 5


enum State { PREP, BATTLE, SHOP }

var wave: int = 0
var state: State = State.PREP

var _countdown_timer: Timer = null


func _ready() -> void:
	add_to_group("wave_handler")
	_ensure_timer()


func start_wave(timer: float = 0.0) -> void:
	if state != State.PREP:
		return

	_ensure_timer()
	if timer > 0.0:
		_countdown_timer.stop()
		_countdown_timer.wait_time = timer
		_countdown_timer.start()
	else:
		_countdown_timer.stop()
		_begin_battle()


func end_wave() -> void:
	# TODO: Call end_wave() from the spawner system once all enemies in the wave are defeated.
	if state != State.BATTLE:
		return

	_set_state(State.SHOP)
	SignalBus.wave_ended.emit(wave)
	if shop_component:
		shop_component.new_cycle(wave)


func end_shop() -> void:
	# TODO: Call end_shop() when the shop phase finishes to return to PREP.
	if state != State.SHOP:
		return

	_set_state(State.PREP)


func get_countdown() -> float:
	if _countdown_timer and not _countdown_timer.is_stopped():
		return _countdown_timer.time_left
	return 0.0


func reset() -> void:
	if _countdown_timer:
		_countdown_timer.stop()
	wave = 0
	_set_state(State.PREP)


func _ensure_timer() -> void:
	if _countdown_timer:
		return
	_countdown_timer = Timer.new()
	_countdown_timer.name = "CountdownTimer"
	_countdown_timer.one_shot = true
	_countdown_timer.timeout.connect(_on_countdown_timeout)
	add_child(_countdown_timer)


func _on_countdown_timeout() -> void:
	if state != State.PREP:
		return
	_begin_battle()


func _begin_battle() -> void:
	if _countdown_timer:
		_countdown_timer.stop()
	wave += 1
	_set_state(State.BATTLE)
	SignalBus.wave_started.emit(wave)


func _set_state(new_state: State) -> void:
	if state == new_state:
		return
	state = new_state
	SignalBus.wave_state_changed.emit(state)

func _unhandled_input(event: InputEvent) -> void:
	# Caller: Godot input system (every unhandled key event).
	# Mutates: nothing directly; forwards to debug_skip_to_wave().
	if not OS.is_debug_build():
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_F9:
			debug_skip_to_wave(debug_target_wave)
		elif event.keycode == KEY_F10:
			debug_skip_to_wave(wave + 1)


func debug_skip_to_wave(target_wave: int) -> void:
	# Caller: _unhandled_input() above (F9/F10); can also be called from the remote inspector.
	# Mutates: wave, state, _countdown_timer; emits wave_state_changed + wave_started via SignalBus.
	if not OS.is_debug_build() or target_wave < 1:
		return

	_ensure_timer()
	_countdown_timer.stop()
	wave = target_wave - 1
	_set_state(State.PREP)  # clean transition even if we were mid-battle or in the shop
	_begin_battle()         # wave += 1 -> BATTLE -> wave_started(target_wave)
	
