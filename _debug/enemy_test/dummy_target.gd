class_name DummyTarget
extends Node2D
## Test stub simulating a Core or Turret for Enemy verification.
## Never modifies production Core or Terminal scripts.

@export var label_name: String = "Core"
@export var target_kind: TargetableComponent.TargetKind = TargetableComponent.TargetKind.CORE
@export var max_hp: float = 100.0
@export var powered: bool = true
@export var toggle_key: Key = KEY_NONE

@export_group("Children")
@export var health: Health
@export var hurtbox: Hurtbox
@export var targetable: TargetableComponent
@export var visual: Polygon2D
@export var status_label: Label


func _ready() -> void:
	targetable.target_kind = target_kind
	hurtbox.damaged.connect(_on_damaged)
	health.changed.connect(_on_health_changed)
	health.died.connect(_on_died)
	health.setup(max_hp)
	_apply_power_state()


func _unhandled_input(event: InputEvent) -> void:
	if toggle_key == KEY_NONE or not health.is_alive():
		return
	if event is InputEventKey:
		var key_event := event as InputEventKey
		if key_event.pressed and not key_event.echo and key_event.keycode == toggle_key:
			powered = not powered
			_apply_power_state()


func _apply_power_state() -> void:
	var active := powered and health.is_alive()
	targetable.set_targetable(active)
	hurtbox.set_active(active)
	_update_visuals()


func _on_damaged(amount: int) -> void:
	health.damage(float(amount))


func _on_health_changed(_current: float, _maximum: float) -> void:
	_update_visuals()


func _on_died() -> void:
	_apply_power_state()


func _update_visuals() -> void:
	if not health.is_alive():
		status_label.text = "%s\nDESTROYED" % label_name
		visual.modulate = Color(0.3, 0.3, 0.3, 0.6)
		return
	var state_text := "ON" if powered else "OFF"
	status_label.text = "%s (%s)\nHP: %d/%d" % [label_name, state_text, int(health.hp), int(health.max_hp)]
	visual.modulate = Color.WHITE if powered else Color(0.45, 0.45, 0.45, 1.0)
