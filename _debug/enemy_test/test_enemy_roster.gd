extends Node2D
## Automated checks + live visual showcase for all 6 Enemy variants.

@export var results_label: Label
@export var core_target: TargetableComponent

var _lines: Array[String] = []
var _passed: int = 0
var _failed: int = 0


func _ready() -> void:
	_run_checks()
	results_label.text = "ENEMY ROSTER CHECKS: %d PASSED / %d FAILED\n\n%s" % [
		_passed,
		_failed,
		"\n".join(_lines),
	]


func _run_checks() -> void:
	# 1. Deadlock base armor (80%) & endless cap (95%)
	var dl := (load("res://scenes/enemy/enemy_deadlock.tscn") as PackedScene).instantiate() as Enemy
	add_child(dl)
	_check("Deadlock starts armored with 80% reduction", dl.targetable.is_armored and is_equal_approx(dl.hurtbox.armor_reduction, 0.8))
	var dmg_taken := [0]
	dl.hurtbox.damaged.connect(func(amt: int) -> void: dmg_taken[0] = amt)
	dl.hurtbox.receive_hit(100)
	_check("Deadlock 80% armor reduces 100 dmg -> 20", dmg_taken[0] == 20)

	dl.apply_wave_scaling(25)
	_check("Deadlock endless scaling caps armor at 95%", is_equal_approx(dl.hurtbox.armor_reduction, 0.95))
	dl.hurtbox.receive_hit(100)
	_check("Deadlock 95% armor reduces 100 dmg -> 5", dmg_taken[0] == 5)
	dl.queue_free()

	# 2. Race-Condition ignores Turrets
	var rc := (load("res://scenes/enemy/enemy_race_condition.tscn") as PackedScene).instantiate() as Enemy
	add_child(rc)
	var t_turret := TargetableComponent.new()
	t_turret.target_kind = TargetableComponent.TargetKind.TURRET
	var t_core := TargetableComponent.new()
	t_core.target_kind = TargetableComponent.TargetKind.CORE
	add_child(t_turret)
	add_child(t_core)
	var picked_rc := rc.targeting.strategy.select_target([t_turret], Vector2.ZERO)
	var picked_rc_core := rc.targeting.strategy.select_target([t_turret, t_core], Vector2.ZERO)
	_check("Race-Condition ignores Turrets & picks Core", picked_rc == null and picked_rc_core == t_core)
	rc.queue_free()

	# 3. Zero-Day prioritizes Turret over closer Core
	var zd := (load("res://scenes/enemy/enemy_zero_day.tscn") as PackedScene).instantiate() as Enemy
	add_child(zd)
	t_core.global_position = Vector2(20, 0)
	t_turret.global_position = Vector2(100, 0)
	var picked_zd := zd.targeting.strategy.select_target([t_core, t_turret], Vector2.ZERO)
	_check("Zero-Day prioritizes Turret over closer Core", picked_zd == t_turret)
	zd.queue_free()

	# 4. Kernel Panic fires 3-way spread & is armored
	var kp := (load("res://scenes/enemy/enemy_kernel_panic.tscn") as PackedScene).instantiate() as Enemy
	add_child(kp)
	var dirs := kp.projectile.fire_pattern.compute_directions(Vector2.ZERO, Vector2(100, 0))
	_check("Kernel Panic is armored (80%) & fires 3-way spread", kp.targetable.is_armored and is_equal_approx(kp.hurtbox.armor_reduction, 0.8) and dirs.size() == 3)
	kp.queue_free()

	t_turret.queue_free()
	t_core.queue_free()


func _check(label: String, ok: bool) -> void:
	if ok:
		_passed += 1
		_lines.append("[PASS] %s" % label)
	else:
		_failed += 1
		_lines.append("[FAIL] %s" % label)
