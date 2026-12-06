class_name DamageFlashComponent extends ColorRect
## Fades a faint red overlay in and out whenever the main core is damaged.

## Color and opacity of the flash.
@export var flash_color: Color = Color(1.0, 0.15, 0.15, 0.22)
## Seconds the flash takes to fade out.
@export var fade_duration: float = 0.35

var _tween: Tween = null


# Callers: Godot Engine (on node ready).
# Behavior & Mutations: Applies the flash color, starts transparent, and listens for core damage.
func _ready() -> void:
	color = flash_color
	modulate.a = 0.0
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	if not SignalBus.core_damaged.is_connected(_on_core_damaged):
		SignalBus.core_damaged.connect(_on_core_damaged)


# Callers: Godot Engine (when node exits scene tree).
# Behavior & Mutations: Disconnects the core damage listener.
func _exit_tree() -> void:
	if SignalBus.core_damaged.is_connected(_on_core_damaged):
		SignalBus.core_damaged.disconnect(_on_core_damaged)


# Callers: SignalBus.core_damaged (_global/signal_bus.gd).
# Behavior & Mutations: Restarts the fade-out from full flash alpha.
func _on_core_damaged(_amount: int) -> void:
	if _tween and _tween.is_valid():
		_tween.kill()
	modulate.a = 1.0
	_tween = create_tween()
	_tween.tween_property(self, "modulate:a", 0.0, fade_duration)
