extends Node2D
## Automated verification suite + live demo for the Upgrade Modules system.

@export var results_label: Label
@export var live_turret: BasicTurret
@export var live_enemy: Enemy
@export var live_status_label: Label

var _lines: Array[String] = []
var _passed: int = 0
var _failed: int = 0


func _ready() -> void:
	_run_all_checks()
	_setup_live_demo()
	results_label.text = "UPGRADE MODULE CHECKS: %d PASSED / %d FAILED\n\n%s" % [
		_passed,
		_failed,
		"\n".join(_lines),
	]


func _process(_delta: float) -> void:
	if live_status_label == null:
		return
	var turret_hp := "DEAD"
	if is_instance_valid(live_turret) and live_turret.health != null:
		turret_hp = "%d/%d" % [int(live_turret.health.hp), int(live_turret.health.max_hp)]
	var enemy_hp := "DEAD"
	if is_instance_valid(live_enemy) and live_enemy.health != null:
		enemy_hp = "%d/%d" % [live_enemy.health.current_health, live_enemy.health.max_health]
	live_status_label.text = "LIVE DEMO (Caliber + Corrosive + Neutron Steal + EM Detection)\nTurret HP: %s | Enemy HP: %s" % [turret_hp, enemy_hp]


func _setup_live_demo() -> void:
	if live_turret == null:
		return
	live_turret.add_upgrade(_load_mod("caliber_upscale"))
	live_turret.add_upgrade(_load_mod("corrosive_round"))
	live_turret.add_upgrade(_load_mod("neutron_steal"))
	live_turret.add_upgrade(_load_mod("electromagnetic_detection"))
	if live_turret.health != null:
		# Damage turret slightly so you can watch Neutron Steal heal it on hit.
		live_turret.health.damage(20.0)


func _run_all_checks() -> void:
	var h := UpgradeHandlerComponent.new()
	h.base_damage = 10.0
	h.base_interval = 1.0
	h.base_range = 100.0
	h.crit_multiplier = 1.5
	add_child(h)

	# 1. Pure stat deltas & percentage modifiers
	_check("Swift Upgrade (-15% interval)", h.try_add_upgrade(_load_mod("swift_upgrade")) and is_equal_approx(h.get_interval(), 0.85))
	_check("Caliber Upscale (+5 dmg)", h.try_add_upgrade(_load_mod("caliber_upscale")) and is_equal_approx(h.get_damage(), 15.0))
	_check("Upgraded Radar (+5 range, +5% crit)", h.try_add_upgrade(_load_mod("upgraded_radar")) and is_equal_approx(h.get_range(), 105.0) and is_equal_approx(h.get_crit_chance(), 0.05))
	_check("Copper Plate (+15 HP)", h.try_add_upgrade(_load_mod("copper_plate")) and is_equal_approx(h.get_health_bonus(), 15.0))
	_clear_handler(h)

	# 2. Overrides + Exclusivity (weapon_core max 1)
	_check("NATO Module fixes interval to 0.02s", h.try_add_upgrade(_load_mod("nato_module")) and is_equal_approx(h.get_interval(), 0.02))
	_check("Weapon Core exclusivity blocks DFA with NATO", not h.try_add_upgrade(_load_mod("dfa_module")))
	_check("Weapon Core exclusivity blocks Pump Action with NATO", not h.try_add_upgrade(_load_mod("pump_action_module")))
	_clear_handler(h)

	# 3. Pump Action range override + AP/HP incompatibility
	_check("Pump Action fixes range to 30", h.try_add_upgrade(_load_mod("pump_action_module")) and is_equal_approx(h.get_range(), 30.0))
	_check("AP Round rejected with Pump Action", not h.try_add_upgrade(_load_mod("ap_round")))
	_check("HP Round rejected with Pump Action", not h.try_add_upgrade(_load_mod("hp_round")))
	_clear_handler(h)

	# 4. Cooling Module 3-stack ramp (1.05^3 = 1.157625x)
	h.base_damage = 10.0
	h.base_crit_chance = 0.0
	h.try_add_upgrade(_load_mod("cooling_module")) # base becomes 11
	var dummy_t := TargetableComponent.new()
	add_child(dummy_t)
	var c0 := h.build_shot_context(dummy_t, Vector2.ZERO)
	var c1 := h.build_shot_context(dummy_t, Vector2.ZERO)
	var c2 := h.build_shot_context(dummy_t, Vector2.ZERO)
	var c3 := h.build_shot_context(dummy_t, Vector2.ZERO)
	var c4 := h.build_shot_context(dummy_t, Vector2.ZERO)
	_check("Cooling Module caps at 3 stacks (1.05^3)", is_equal_approx(c0.damage, 11.0) and is_equal_approx(c3.damage, 11.0 * pow(1.05, 3)) and is_equal_approx(c4.damage, c3.damage))
	_clear_handler(h)

	# 5. Overcharged Round (every 6th shot 1.5x)
	h.try_add_upgrade(_load_mod("overcharged_round")) # base 10 + 5 = 15
	for _i in range(5):
		h.build_shot_context(dummy_t, Vector2.ZERO)
	var charged := h.build_shot_context(dummy_t, Vector2.ZERO)
	_check("Overcharged Round 6th shot deals 1.5x", is_equal_approx(charged.damage, 15.0 * 1.5))
	_clear_handler(h)

	# 6. AP Round & HP Round vs Armored (AP Round: -20% base dmg -> 8.0, +50% vs Armored -> 12.0)
	dummy_t.is_armored = true
	h.try_add_upgrade(_load_mod("ap_round"))
	var ap_ctx := h.build_shot_context(dummy_t, Vector2.ZERO)
	_check("AP Round (-20% dmg, +50% vs Armored -> 12.0)", is_equal_approx(ap_ctx.damage, 12.0))
	_clear_handler(h)

	h.try_add_upgrade(_load_mod("hp_round"))
	var hp_ctx := h.build_shot_context(dummy_t, Vector2.ZERO)
	_check("HP Round deals 0 vs Armored", is_equal_approx(hp_ctx.damage, 0.0))
	_clear_handler(h)

	# 7. DFA sub-range bonus (within 20 -> 115%)
	dummy_t.is_armored = false
	dummy_t.global_position = Vector2(15.0, 0.0)
	h.try_add_upgrade(_load_mod("dfa_module")) # 10 + 220 = 230
	var dfa_near := h.build_shot_context(dummy_t, Vector2.ZERO)
	dummy_t.global_position = Vector2(50.0, 0.0)
	var dfa_far := h.build_shot_context(dummy_t, Vector2.ZERO)
	_check("DFA Module 115% inside sub-range 20", is_equal_approx(dfa_near.damage, 230.0 * 1.15) and is_equal_approx(dfa_far.damage, 230.0))
	_clear_handler(h)

	# 8. Lifesteal signal (Neutron Steal 5%)
	var healed_amount := [0.0]
	h.heal_requested.connect(func(amt: float) -> void: healed_amount[0] += amt)
	h.try_add_upgrade(_load_mod("neutron_steal"))
	var ls_ctx := h.build_shot_context(dummy_t, Vector2.ZERO)
	h.notify_hit(null, ls_ctx)
	_check("Neutron Steal requests 5% heal on hit", is_equal_approx(healed_amount[0], ls_ctx.damage * 0.05))
	_clear_handler(h)

	dummy_t.queue_free()
	h.queue_free()


func _clear_handler(h: UpgradeHandlerComponent) -> void:
	while not h.equipped.is_empty():
		h.remove_upgrade_at(0)


func _load_mod(mod_name: String) -> TurretUpgradeResource:
	for tier: String in ["common", "rare", "epic", "legendary"]:
		var p := "res://data/upgrades/modules/%s/%s.tres" % [tier, mod_name]
		if ResourceLoader.exists(p):
			return load(p) as TurretUpgradeResource
	return load("res://data/upgrades/modules/%s.tres" % mod_name) as TurretUpgradeResource


func _check(label: String, ok: bool) -> void:
	if ok:
		_passed += 1
		_lines.append("[PASS] %s" % label)
	else:
		_failed += 1
		_lines.append("[FAIL] %s" % label)
