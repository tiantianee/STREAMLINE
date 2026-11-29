extends Node2D
## Test scene driver for terminal generation.
## Row 1: fixed seed (42) for 1x1, 2x2, 3x3.
## Row 2: randomised seeds for 1x1, 2x2, 3x3.
## Press Space to regenerate row 2 with new random seeds.

const TERMINAL_SCENE := preload("res://scenes/player/terminal.tscn")
const DATA_1X1 := preload("res://data/terminals/terminal_1x1.tres")
const DATA_2X2 := preload("res://data/terminals/terminal_2x2.tres")
const DATA_3X3 := preload("res://data/terminals/terminal_3x3.tres")

const FIXED_SEED := 42
const SPACING := 300
const ROW2_Y := 350

var _random_row: Array[Terminal] = []

func _ready() -> void:
	_build_fixed_row()
	_build_random_row()

func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.physical_keycode == KEY_SPACE:
			_rebuild_random_row()

# ---------------------------------------------------------------------------

func _build_fixed_row() -> void:
	var datas: Array = [DATA_1X1, DATA_2X2, DATA_3X3]
	for i in datas.size():
		var data: TerminalData = datas[i]
		var t: Terminal = TERMINAL_SCENE.instantiate()
		add_child(t)
		t.position = Vector2(SPACING * i + 100, 100)
		t.setup(data, FIXED_SEED)
		print("=== Fixed seed=%d  size=%s ===" % [FIXED_SEED, data.size])
		print(t.layout.debug_string())
		print("")

func _build_random_row() -> void:
	var datas: Array = [DATA_1X1, DATA_2X2, DATA_3X3]
	for i in datas.size():
		var data: TerminalData = datas[i]
		var t: Terminal = TERMINAL_SCENE.instantiate()
		add_child(t)
		t.position = Vector2(SPACING * i + 100, ROW2_Y)
		var s := randi()
		t.setup(data, s)
		_random_row.append(t)
		print("=== Random seed=%d  size=%s ===" % [s, data.size])
		print(t.layout.debug_string())
		print("")

func _rebuild_random_row() -> void:
	for t in _random_row:
		t.queue_free()
	_random_row.clear()
	_build_random_row()
