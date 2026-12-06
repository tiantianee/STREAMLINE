class_name Core extends Node2D
## Thin root node — holds refs only. All behaviour lives in children.

@export var is_main: bool = false
@export var base_health: int = 100
@export var health_per_wave: int = 10
@export var heal_on_growth: bool = true

@onready var sprite: Sprite2D = $Sprite2D
@onready var grid_body: GridBody = $GridBody
@onready var draggable_body: DraggableBody = $DraggableBody
@onready var energy: EnergyComponent = $EnergyComponent
@onready var tooltip: TooltipComponent = $TooltipComponent
@onready var health: Health = $Health
@onready var hurtbox: Hurtbox = $Hurtbox if has_node("Hurtbox") else null
@onready var targetable: TargetableComponent = $TargetableComponent if has_node("TargetableComponent") else null
@onready var penalty_label: Label = $PenaltyLabel if has_node("PenaltyLabel") else null

var _is_dead: bool = false
var _last_hp: float = 0.0


func _ready() -> void:
	if energy:
		energy.charge_changed.connect(_on_charge_changed)
		_on_charge_changed(energy.charge)

	if health:
		health.died.connect(_on_health_died)
		if is_main:
			health.setup(float(base_health))
		_last_hp = health.hp
		health.changed.connect(_on_health_changed)
	if hurtbox:
		hurtbox.damaged.connect(_on_hurtbox_damaged)
	if targetable:
		targetable.target_kind = TargetableComponent.TargetKind.CORE if is_main else TargetableComponent.TargetKind.MINI_CORE
		targetable.set_targetable(true)

	if is_main:
		add_to_group("main_core")
		SignalBus.wave_ended.connect(_on_wave_ended)
		SignalBus.core_died.connect(_on_core_died)
	else:
		_update_penalty_label()


func _exit_tree() -> void:
	if SignalBus.wave_ended.is_connected(_on_wave_ended):
		SignalBus.wave_ended.disconnect(_on_wave_ended)
	if SignalBus.core_died.is_connected(_on_core_died):
		SignalBus.core_died.disconnect(_on_core_died)


func set_mini_health(max_health_value: int) -> void:
	if health:
		health.setup(float(max_health_value))
	_update_penalty_label()


func _update_penalty_label() -> void:
	if is_main:
		if penalty_label:
			penalty_label.visible = false
		return
	if not penalty_label:
		penalty_label = Label.new()
		penalty_label.name = "PenaltyLabel"
		add_child(penalty_label)
	var max_hp_int: int = int(roundf(health.max_hp)) if health else 0
	penalty_label.text = "-%d" % max_hp_int
	penalty_label.visible = true


func _on_wave_ended(wave: int) -> void:
	if _is_dead or not is_main or not health:
		return
	var new_max: int = base_health + health_per_wave * wave
	var current_max: int = int(roundf(health.max_hp))
	if new_max <= current_max:
		return
	var delta: int = new_max - current_max
	health.max_hp = float(new_max)
	if heal_on_growth:
		health.heal(float(delta))
	else:
		health.changed.emit(health.hp, health.max_hp)


func _on_core_died(is_main_flag: bool, max_health: int) -> void:
	if _is_dead or not is_main or is_main_flag or not health:
		return
	health.damage(float(max_health))


func _on_hurtbox_damaged(amount: int) -> void:
	if health:
		health.damage(float(amount))


# Caller: Health.changed (terminal Health).
# Mutates: _last_hp; emits SignalBus.core_damaged when the main core loses HP.
func _on_health_changed(current: float, _maximum: float) -> void:
	var lost := _last_hp - current
	_last_hp = current
	if lost > 0.0 and is_main:
		SignalBus.core_damaged.emit(int(roundf(lost)))


func _on_health_died() -> void:
	if _is_dead:
		return
	_is_dead = true
	if targetable:
		targetable.set_targetable(false)
	if hurtbox:
		hurtbox.set_active(false)
	var max_hp_int: int = int(roundf(health.max_hp)) if health else 0
	SignalBus.core_died.emit(is_main, max_hp_int)
	if not is_main:
		if grid_body:
			grid_body.release()
		queue_free()


func _on_charge_changed(new_charge: int) -> void:
	if sprite:
		sprite.modulate = Color.WHITE if new_charge > 0 else Color(0.8, 0.8, 0.8, 1.0)
