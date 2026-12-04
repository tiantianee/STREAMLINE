class_name ShotContext
extends RefCounted
## Minimal per-shot data packet passed through UpgradeEffect hooks.
## Keeps effects decoupled from BasicTurret and Enemy internals.

var base_damage: float = 0.0
var damage: float = 0.0
var is_crit: bool = false
var target_is_armored: bool = false
var distance_to_target: float = 0.0
var target_id: int = 0
