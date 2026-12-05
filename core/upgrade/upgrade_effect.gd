class_name UpgradeEffect
extends Resource
## Base Strategy Resource for special turret upgrade behaviors.
## Subclass this to create reusable gimmicks configurable in the Inspector.
## Store any per-turret runtime state inside the provided `state` Dictionary.


## Called right before a bullet spawns. Mutate `ctx.damage` (e.g. ramp, periodic, armor, sub-range).
func on_before_fire(_ctx: ShotContext, _state: Dictionary) -> void:
	pass


## Called when a bullet hits a target Hurtbox. Use `handler` signals/helpers for heal or DoT.
func on_hit(_ctx: ShotContext, _hurtbox: Hurtbox, _handler: UpgradeHandlerComponent, _state: Dictionary) -> void:
	pass


## Called when an enemy projectile hits the turret. Return true to deflect/negate the hit.
func on_incoming_hit(_damage: int, _state: Dictionary) -> bool:
	return false


## Called when an enemy TargetableComponent enters turret range (or when this upgrade is equipped).
func on_enemy_entered_range(_target: TargetableComponent, _source_id: int, _state: Dictionary) -> void:
	pass


## Called when an enemy TargetableComponent exits turret range (or when this upgrade is unequipped).
func on_enemy_exited_range(_target: TargetableComponent, _source_id: int, _state: Dictionary) -> void:
	pass
