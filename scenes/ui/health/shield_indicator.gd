class_name ShieldIndicator extends HealthIndicator
## Shows "current / max" shield HP for a ShieldPlugin. Updates via SignalBus.shield_hp_changed.

## Assign the ShieldPlugin node (falls back to parent if unset).
@export var shield_plugin: ShieldPlugin


## Caller: Godot, once, when ShieldIndicator enters the tree.
## Mutates: shield_plugin (fallback to parent); connects SignalBus.shield_hp_changed; text, visible; hides on error.
func _ready() -> void:
	if shield_plugin == null:
		shield_plugin = get_parent() as ShieldPlugin

	if shield_plugin == null:
		push_error("%s: assign a ShieldPlugin or make it a child of one; hiding." % name)
		hide()
		return

	SignalBus.shield_hp_changed.connect(_on_shield_hp_changed)
	_on_health_changed(shield_plugin._current_protection, shield_plugin.get_shield_protection())


## Caller: Godot, every frame while recharging.
## Mutates: text (shows live recharge countdown when shield is at 0).
func _process(_delta: float) -> void:
	if shield_plugin and shield_plugin._current_protection <= 0.0:
		text = "Recharging... %.0fs" % maxf(0.0, shield_plugin._recharge_timer)
		visible = true


## Caller: SignalBus.shield_hp_changed (emitted by shield_plugin.gd).
## Mutates: text, visible (via HealthIndicator._on_health_changed).
func _on_shield_hp_changed(provider: Node, current_hp: float, max_hp: float) -> void:
	if provider != shield_plugin:
		return
	if current_hp <= 0.0:
		text = "Recharging... %.0fs" % maxf(0.0, shield_plugin._recharge_timer)
		visible = true
		return
	_on_health_changed(current_hp, max_hp)
