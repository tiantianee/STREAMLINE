class_name ShieldIndicator extends HealthIndicator
## Draws a blue shield-capacity bar for a ShieldPlugin. Updates via SignalBus.shield_hp_changed.

## Blue shield fill.
const SHIELD_FILL_TEXTURE: Texture2D = preload("res://assets/texture/shield_hp.png")

## Assign the ShieldPlugin node (falls back to parent if unset).
@export var shield_plugin: ShieldPlugin


## Caller: Godot, once, when ShieldIndicator enters the tree.
## Mutates: textures, range, value; shield_plugin (fallback to parent); connects SignalBus.shield_hp_changed; hides on error.
func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_under = DEFAULT_BACK_TEXTURE
	texture_progress = SHIELD_FILL_TEXTURE
	texture_over = DEFAULT_OVER_TEXTURE
	min_value = 0.0
	value = 0.0

	if shield_plugin == null:
		shield_plugin = get_parent() as ShieldPlugin

	if shield_plugin == null:
		push_error("%s: assign a ShieldPlugin or make it a child of one; hiding." % name)
		hide()
		return

	if not SignalBus.shield_hp_changed.is_connected(_on_shield_hp_changed):
		SignalBus.shield_hp_changed.connect(_on_shield_hp_changed)
	_on_health_changed(shield_plugin._current_protection, shield_plugin.get_shield_protection())


## Caller: Godot, every frame while recharging.
## Mutates: value, visible (keeps an empty blue bar on screen until the shield comes back).
func _process(_delta: float) -> void:
	if shield_plugin and shield_plugin._current_protection <= 0.0:
		value = 0.0
		visible = true


## Caller: SignalBus.shield_hp_changed (emitted by shield_plugin.gd).
## Mutates: max_value, value, visible (via HealthIndicator._on_health_changed).
func _on_shield_hp_changed(provider: Node, current_hp: float, max_hp: float) -> void:
	if provider != shield_plugin:
		return
	_on_health_changed(current_hp, max_hp)
