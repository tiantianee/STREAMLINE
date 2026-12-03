extends Node2D

@onready var wave_handler: WaveHandler = $WaveHandler
@onready var status_label: Label = $StatusLabel


func _ready() -> void:
	SignalBus.wave_started.connect(_on_wave_started)
	SignalBus.wave_ended.connect(_on_wave_ended)
	SignalBus.wave_state_changed.connect(_on_wave_state_changed)
	_update_label()


func _exit_tree() -> void:
	if SignalBus.wave_started.is_connected(_on_wave_started):
		SignalBus.wave_started.disconnect(_on_wave_started)
	if SignalBus.wave_ended.is_connected(_on_wave_ended):
		SignalBus.wave_ended.disconnect(_on_wave_ended)
	if SignalBus.wave_state_changed.is_connected(_on_wave_state_changed):
		SignalBus.wave_state_changed.disconnect(_on_wave_state_changed)


func _process(_delta: float) -> void:
	_update_label()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey:
		var key := event as InputEventKey
		if key.pressed and not key.echo:
			match key.physical_keycode:
				KEY_S:
					wave_handler.start_wave(3.0)
				KEY_E:
					wave_handler.end_wave()
				KEY_P:
					wave_handler.end_shop()
				KEY_R:
					wave_handler.reset()


func _update_label() -> void:
	var state_name: String = WaveHandler.State.keys()[wave_handler.state]
	var countdown: float = wave_handler.get_countdown()
	status_label.text = "Wave: %d\nState: %s\nCountdown: %.2fs\n\n[S] Start Wave (3s)  [E] End Wave  [P] End Shop (Prep)  [R] Reset" % [
		wave_handler.wave,
		state_name,
		countdown,
	]


func _on_wave_started(w: int) -> void:
	print("[SignalBus] wave_started(%d)" % w)


func _on_wave_ended(w: int) -> void:
	print("[SignalBus] wave_ended(%d)" % w)


func _on_wave_state_changed(new_state: int) -> void:
	var state_name: String = WaveHandler.State.keys()[new_state]
	print("[SignalBus] wave_state_changed(%s / %d)" % [state_name, new_state])
