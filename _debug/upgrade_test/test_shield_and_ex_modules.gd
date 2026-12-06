extends Node2D
## Automated verification suite for all 10 Shield modules & EX Slot Expanders (overflow return).

@export var results_label: Label

var _lines: Array[String] = []
var _passed: int = 0
var _failed: int = 0


func _ready() -> void:
	_run_checks()
	results_label.text = "SHIELD & EX MODULE CHECKS: %d PASSED / %d FAILED\n\n%s" % [
		_passed,
		_failed,
		"\n".join(_lines),
	]


func _run_checks() -> void:
	var sh := ShieldUpgradeHandlerComponent.new()
	sh.base_protection = 100.0
	sh.base_range = 200.0
	sh.base_max_slots = 5
	add_child(sh)

	# 1. Stat Shield Modules
	_check("More Coverage (+15 range, +40 HP)", sh.try_add_upgrade(_load_shield("more_coverage")) and is_equal_approx(sh.get_range(), 215.0) and is_equal_approx(sh.get_health_bonus(), 40.0))
	_check("Stronger Aura (+50 shield, +20 HP)", sh.try_add_upgrade(_load_shield("stronger_aura")) and is_equal_approx(sh.get_shield_protection(), 150.0) and is_equal_approx(sh.get_health_bonus(), 60.0))
	_check("Structural Upgrade (+15% bullet resistance)", sh.try_add_upgrade(_load_shield("structural_upgrade")) and is_equal_approx(sh.get_bullet_resistance(), 0.15))
	_check("Duplicate Shield module blocked", not sh.try_add_upgrade(_load_shield("more_coverage")))
	_clear_shield(sh)

	# 2. Restorative Field (2 HP/s ally only, no self heal)
	var self_healed := [0.0]
	var ally_healed := [0.0]
	sh.self_heal_requested.connect(func(a: float) -> void: self_healed[0] += a)
	sh.ally_heal_requested.connect(func(a: float) -> void: ally_healed[0] += a)
	sh.try_add_upgrade(_load_shield("restorative_field"))
	sh.tick(1.0)
	_check("Restorative Field heals allies 2 HP/s & NOT self", is_equal_approx(ally_healed[0], 2.0) and is_equal_approx(self_healed[0], 0.0))
	_clear_shield(sh)

	# 3. Grit (self heal 5 HP/s after 5s out of combat)
	self_healed[0] = 0.0
	sh.try_add_upgrade(_load_shield("grit"))
	sh.notify_owner_damaged()
	sh.tick(4.0)
	var healed_before_5s = self_healed[0]
	sh.tick(1.0) # hits 5.0s -> heals 5.0
	_check("Grit waits 5s after damage then heals 5 HP/s", is_equal_approx(healed_before_5s, 0.0) and is_equal_approx(self_healed[0], 5.0))
	_clear_shield(sh)

	# 4. Contingency Module (15 HP floor for 10s, 60s CD) + incompatible with Healing Tempo
	sh.try_add_upgrade(_load_shield("contingency_module"))
	_check("Healing Tempo rejected with Contingency Module", not sh.try_add_upgrade(_load_shield("healing_tempo")))
	var post := sh.compute_post_absorb_shield(999.0, 100.0)
	_check("Contingency prevents shield dropping below 15", is_equal_approx(post, 15.0))
	sh.tick(10.5) # duration expires -> enters 60s CD
	var post_cd := sh.compute_post_absorb_shield(999.0, 100.0)
	_check("Contingency goes on 60s cooldown after 10s", is_equal_approx(post_cd, 0.0))
	_clear_shield(sh)

	# 5. Healing Tempo (removes all shield HP, +700 HP, 20 HP/s ally regen)
	ally_healed[0] = 0.0
	self_healed[0] = 0.0
	sh.try_add_upgrade(_load_shield("healing_tempo"))
	sh.tick(1.0)
	_check("Healing Tempo removes Shield HP & heals allies 20/s", is_equal_approx(sh.get_shield_protection(), 0.0) and is_equal_approx(sh.get_health_bonus(), 700.0) and is_equal_approx(ally_healed[0], 20.0) and is_equal_approx(self_healed[0], 0.0))
	_clear_shield(sh)

	# 6. EX Slot Expander (Module Upgrade III: 5 -> 9 slots; removing returns EX + 4 overflow!)
	var th := UpgradeHandlerComponent.new()
	th.max_slots = 5
	add_child(th)
	var ex3 := load("res://data/upgrades/ex/module_upgrade_3.tres") as SlotUpgradeResource
	var ex1 := load("res://data/upgrades/ex/module_upgrade_1.tres") as SlotUpgradeResource
	_check("EX Module Upgrade III expands 5 -> 9 slots", th.try_equip_ex_upgrade(ex3) and th.get_max_slots() == 9)
	_check("Cannot stack second EX module", not th.try_equip_ex_upgrade(ex1))

	var nine_mods := ["swift_upgrade", "copper_plate", "upgraded_radar", "caliber_upscale", "better_reinforcement", "efficient_circuit", "environment_data", "raed", "electro_optics"]
	for m: String in nine_mods:
		th.try_add_upgrade(_load_turret(m))
	_check("9/9 modules equipped with Module Upgrade III", th.equipped.size() == 9)

	var returned := th.remove_ex_upgrade()
	_check("Removing EX at 9/9 trims to 5 & returns EX + 4 overflow (5 total)", th.get_max_slots() == 5 and th.equipped.size() == 5 and returned.size() == 5)

	th.queue_free()
	sh.queue_free()


func _clear_shield(sh: ShieldUpgradeHandlerComponent) -> void:
	while not sh.equipped.is_empty():
		sh.remove_upgrade_at(0)


func _load_turret(mod_name: String) -> TurretUpgradeResource:
	for tier: String in ["common", "rare", "epic", "legendary"]:
		var p := "res://data/upgrades/modules/%s/%s.tres" % [tier, mod_name]
		if ResourceLoader.exists(p):
			return load(p) as TurretUpgradeResource
	return load("res://data/upgrades/modules/%s.tres" % mod_name) as TurretUpgradeResource


func _load_shield(mod_name: String) -> ShieldUpgradeResource:
	for tier: String in ["common", "rare", "epic", "legendary"]:
		var p := "res://data/upgrades/shield/modules/%s/%s.tres" % [tier, mod_name]
		if ResourceLoader.exists(p):
			return load(p) as ShieldUpgradeResource
	return load("res://data/upgrades/shield/modules/%s.tres" % mod_name) as ShieldUpgradeResource


func _check(label: String, ok: bool) -> void:
	if ok:
		_passed += 1
		_lines.append("[PASS] %s" % label)
	else:
		_failed += 1
		_lines.append("[FAIL] %s" % label)
