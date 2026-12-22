class_name Core extends Node2D
## Thin root node — holds refs only. All behaviour lives in children.

@export var is_main: bool = false
@export var base_health: int = 100
@export var health_per_wave: int = 10
@export var heal_on_growth: bool = true

@onready var sprite: CanvasItem = get_node_or_null("Sprite2D") if has_node("Sprite2D") else get_node_or_null("AnimatedSprite2D")
@onready var grid_body: GridBody = $GridBody
@onready var supply: PowerSupplyComponent = get_node_or_null("PowerSupplyComponent") as PowerSupplyComponent
@onready var tooltip: TooltipComponent = $TooltipComponent
@onready var health: Health = $Health
@onready var hurtbox: Hurtbox = $Hurtbox if has_node("Hurtbox") else null
@onready var targetable: TargetableComponent = $TargetableComponent if has_node("TargetableComponent") else null

var _is_dead: bool = false
var _last_hp: float = 0.0


func _ready() -> void:
	if supply:
		if not SignalBus.power_supply_voltage_changed.is_connected(_on_supply_voltage_changed):
			SignalBus.power_supply_voltage_changed.connect(_on_supply_voltage_changed)
		_on_supply_voltage_changed(supply, supply.voltage)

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


func _exit_tree() -> void:
	if SignalBus.wave_ended.is_connected(_on_wave_ended):
		SignalBus.wave_ended.disconnect(_on_wave_ended)
	if SignalBus.core_died.is_connected(_on_core_died):
		SignalBus.core_died.disconnect(_on_core_died)
	if SignalBus.power_supply_voltage_changed.is_connected(_on_supply_voltage_changed):
		SignalBus.power_supply_voltage_changed.disconnect(_on_supply_voltage_changed)


func set_mini_health(max_health_value: int) -> void:
	if health:
		health.setup(float(max_health_value))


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


func _on_supply_voltage_changed(supplier: Node, new_voltage: float) -> void:
	if supplier != supply:
		return
	if sprite:
		sprite.modulate = Color.WHITE if new_voltage > 0.0 else Color(0.8, 0.8, 0.8, 1.0)


# Callers: TooltipComponent power readout (core/components/tooltip_component.gd).
# Behavior & Mutations: Returns live source voltage and island current; no mutations.
func get_power_stats() -> Dictionary:
	if supply == null:
		return {}
	return {
		"Voltage": "%.1f V" % supply.voltage,
		"Current": "%.2f A" % supply.delivered_current,
	}
