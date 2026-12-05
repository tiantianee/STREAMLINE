class_name TargetableComponent
extends Area2D
## Advertises whether an entity is currently a valid target and what kind it is.
## Never exposes parent Energy or Health internals; the owner updates `is_targetable`.

enum TargetKind {
	CORE,
	MINI_CORE,
	TURRET,
	ENEMY,
}

signal targetability_changed(is_targetable: bool)
signal fire_rate_modifier_changed(source_id: int, multiplier: float)

@export var target_kind: TargetKind = TargetKind.TURRET
@export var is_armored: bool = false
@export var is_targetable: bool = true:
	set(value):
		if is_targetable == value:
			return
		is_targetable = value
		targetability_changed.emit(is_targetable)


func _ready() -> void:
	monitoring = false
	monitorable = true


func _exit_tree() -> void:
	if is_targetable:
		is_targetable = false


func set_targetable(value: bool) -> void:
	is_targetable = value


func set_fire_rate_modifier(source_id: int, multiplier: float) -> void:
	fire_rate_modifier_changed.emit(source_id, multiplier)


func clear_fire_rate_modifier(source_id: int) -> void:
	fire_rate_modifier_changed.emit(source_id, 1.0)
