class_name UpgradeHandlerComponent
extends Node
## Owns equipped TurretUpgradeResources, enforces equip rules, computes effective stats,
## and dispatches reusable UpgradeEffect Strategy Resources.

signal upgrades_changed
signal stats_changed(effective_range: float, health_bonus: float, health_multiplier: float)
signal heal_requested(amount: float)
signal equip_rejected(reason: String)

const MIN_INTERVAL: float = 0.02
const MIN_RANGE: float = 15.0

@export_group("Base Stats")
@export var base_damage: float = 1.0
@export var base_interval: float = 1.0
@export var base_range: float = 175.0
@export var base_crit_chance: float = 0.0
@export var crit_multiplier: float = 1.5
@export var max_slots: int = 5

var equipped: Array[TurretUpgradeResource] = []
var ex_upgrade: SlotUpgradeResource = null

## Parallel array to `equipped`: each slot stores a Dictionary keyed by effect index -> state Dict.
var _slot_states: Array[Dictionary] = []
var _enemies_in_range: Array[TargetableComponent] = []


func get_max_slots() -> int:
	return max_slots + (ex_upgrade.bonus_slots if ex_upgrade != null else 0)


func can_equip(upgrade: TurretUpgradeResource) -> String:
	if upgrade == null:
		return "Invalid upgrade."
	if equipped.size() >= get_max_slots():
		return "No empty upgrade slots."

	for existing: TurretUpgradeResource in equipped:
		if not upgrade.id.is_empty() and existing.id == upgrade.id:
			return "%s is already equipped." % upgrade.display_name
		if not upgrade.exclusive_group.is_empty() and existing.exclusive_group == upgrade.exclusive_group:
			return "Cannot equip more than 1 %s module." % String(upgrade.exclusive_group)
		if upgrade.incompatible_ids.has(existing.id) or existing.incompatible_ids.has(upgrade.id):
			return "%s is incompatible with %s." % [upgrade.display_name, existing.display_name]

	return ""


func try_add_upgrade(upgrade: TurretUpgradeResource) -> bool:
	var reason := can_equip(upgrade)
	if not reason.is_empty():
		equip_rejected.emit(reason)
		return false

	var slot_state: Dictionary = {}
	equipped.append(upgrade)
	_slot_states.append(slot_state)
	_apply_aura_for_upgrade(upgrade, slot_state, true)
	_emit_changes()
	AudioManager.play_sfx(&"upgrade")
	return true


func remove_upgrade_at(slot_index: int) -> TurretUpgradeResource:
	if slot_index < 0 or slot_index >= equipped.size():
		return null
	var removed := equipped[slot_index]
	var slot_state := _slot_states[slot_index]
	_apply_aura_for_upgrade(removed, slot_state, false)
	equipped.remove_at(slot_index)
	_slot_states.remove_at(slot_index)
	_emit_changes()
	return removed


func remove_upgrade_by_id(upgrade_id: StringName) -> bool:
	for i in range(equipped.size()):
		if equipped[i].id == upgrade_id:
			remove_upgrade_at(i)
			return true
	return false


func try_equip_ex_upgrade(upgrade: SlotUpgradeResource) -> bool:
	if upgrade == null or ex_upgrade != null:
		equip_rejected.emit("EX slot already occupied.")
		return false
	ex_upgrade = upgrade
	_emit_changes()
	return true


## Removes the EX slot expander and returns [old_ex, ...overflow_modules] to return to inventory.
func remove_ex_upgrade() -> Array[PluginUpgradeResource]:
	var returned: Array[PluginUpgradeResource] = []
	if ex_upgrade == null:
		return returned
	returned.append(ex_upgrade)
	ex_upgrade = null

	var limit := get_max_slots()
	while equipped.size() > limit:
		var overflow: TurretUpgradeResource = equipped.pop_back()
		var slot_state: Dictionary = _slot_states.pop_back()
		_apply_aura_for_upgrade(overflow, slot_state, false)
		returned.append(overflow)

	_emit_changes()
	return returned


# ---------------------------------------------------------------------------
# Effective Stat Calculations
# ---------------------------------------------------------------------------

func get_damage() -> float:
	var total := base_damage
	var mult := 1.0
	for upgrade: TurretUpgradeResource in equipped:
		total += upgrade.damage_bonus
		mult *= upgrade.damage_multiplier
	return maxf(total * mult, 0.0)


func get_interval() -> float:
	var total := base_interval
	var mult := 1.0
	for upgrade: TurretUpgradeResource in equipped:
		if upgrade.interval_override >= 0.0:
			total = upgrade.interval_override
	for upgrade: TurretUpgradeResource in equipped:
		total -= upgrade.interval_reduction
		mult *= upgrade.interval_multiplier
	return maxf(total * mult, MIN_INTERVAL)


func get_range() -> float:
	var total := base_range
	var mult := 1.0
	for upgrade: TurretUpgradeResource in equipped:
		if upgrade.range_override >= 0.0:
			total = upgrade.range_override
	for upgrade: TurretUpgradeResource in equipped:
		total += upgrade.radius
		mult *= upgrade.range_multiplier
	return maxf(total * mult, MIN_RANGE)


func get_health_bonus() -> float:
	var total := 0.0
	for upgrade: TurretUpgradeResource in equipped:
		total += upgrade.health_bonus
	return total


func get_health_multiplier() -> float:
	var mult := 1.0
	for upgrade: TurretUpgradeResource in equipped:
		mult *= upgrade.health_multiplier
	return maxf(mult, 0.05)


func get_crit_chance() -> float:
	var total := base_crit_chance
	for upgrade: TurretUpgradeResource in equipped:
		total += upgrade.crit_chance_bonus
	return clampf(total, 0.0, 1.0)


func get_active_bullet_scene(default_scene: PackedScene) -> PackedScene:
	for i in range(equipped.size() - 1, -1, -1):
		if equipped[i].bullet_scene != null:
			return equipped[i].bullet_scene
	return default_scene


# ---------------------------------------------------------------------------
# Combat & Aura Hook Dispatch
# ---------------------------------------------------------------------------

func build_shot_context(target: TargetableComponent, origin: Vector2) -> ShotContext:
	var ctx := ShotContext.new()
	ctx.base_damage = get_damage()
	ctx.damage = ctx.base_damage
	ctx.is_crit = randf() < get_crit_chance()
	if ctx.is_crit:
		ctx.damage *= crit_multiplier

	if target != null and is_instance_valid(target):
		ctx.target_is_armored = target.is_armored
		ctx.distance_to_target = origin.distance_to(target.global_position)
		ctx.target_id = target.get_instance_id()

	for slot_idx in range(equipped.size()):
		var upgrade := equipped[slot_idx]
		var slot_state := _slot_states[slot_idx]
		for fx_idx in range(upgrade.effects.size()):
			var fx := upgrade.effects[fx_idx]
			if fx == null:
				continue
			fx.on_before_fire(ctx, _get_fx_state(slot_state, fx_idx))

	ctx.damage = maxf(ctx.damage, 0.0)
	return ctx


func notify_hit(hurtbox: Hurtbox, ctx: ShotContext) -> void:
	if ctx == null:
		return
	for slot_idx in range(equipped.size()):
		var upgrade := equipped[slot_idx]
		var slot_state := _slot_states[slot_idx]
		for fx_idx in range(upgrade.effects.size()):
			var fx := upgrade.effects[fx_idx]
			if fx == null:
				continue
			fx.on_hit(ctx, hurtbox, self, _get_fx_state(slot_state, fx_idx))


func should_deflect_incoming_hit(damage: int) -> bool:
	for slot_idx in range(equipped.size()):
		var upgrade := equipped[slot_idx]
		var slot_state := _slot_states[slot_idx]
		for fx_idx in range(upgrade.effects.size()):
			var fx := upgrade.effects[fx_idx]
			if fx != null and fx.on_incoming_hit(damage, _get_fx_state(slot_state, fx_idx)):
				return true
	return false


func on_enemy_entered_range(target: TargetableComponent) -> void:
	if target == null or _enemies_in_range.has(target):
		return
	_enemies_in_range.append(target)
	for slot_idx in range(equipped.size()):
		var upgrade := equipped[slot_idx]
		var slot_state := _slot_states[slot_idx]
		for fx_idx in range(upgrade.effects.size()):
			var fx := upgrade.effects[fx_idx]
			if fx != null:
				fx.on_enemy_entered_range(target, get_instance_id(), _get_fx_state(slot_state, fx_idx))


func on_enemy_exited_range(target: TargetableComponent) -> void:
	if target == null or not _enemies_in_range.has(target):
		return
	_enemies_in_range.erase(target)
	for slot_idx in range(equipped.size()):
		var upgrade := equipped[slot_idx]
		var slot_state := _slot_states[slot_idx]
		for fx_idx in range(upgrade.effects.size()):
			var fx := upgrade.effects[fx_idx]
			if fx != null:
				fx.on_enemy_exited_range(target, get_instance_id(), _get_fx_state(slot_state, fx_idx))


func request_heal(amount: float) -> void:
	if amount > 0.0:
		heal_requested.emit(amount)


func _exit_tree() -> void:
	for enemy: TargetableComponent in _enemies_in_range:
		if is_instance_valid(enemy):
			enemy.clear_fire_rate_modifier(get_instance_id())
	_enemies_in_range.clear()


func _apply_aura_for_upgrade(upgrade: TurretUpgradeResource, slot_state: Dictionary, entering: bool) -> void:
	for enemy: TargetableComponent in _enemies_in_range:
		if not is_instance_valid(enemy):
			continue
		for fx_idx in range(upgrade.effects.size()):
			var fx := upgrade.effects[fx_idx]
			if fx == null:
				continue
			if entering:
				fx.on_enemy_entered_range(enemy, get_instance_id(), _get_fx_state(slot_state, fx_idx))
			else:
				fx.on_enemy_exited_range(enemy, get_instance_id(), _get_fx_state(slot_state, fx_idx))


func _get_fx_state(slot_state: Dictionary, fx_idx: int) -> Dictionary:
	if not slot_state.has(fx_idx):
		slot_state[fx_idx] = {}
	return slot_state[fx_idx] as Dictionary


func _emit_changes() -> void:
	upgrades_changed.emit()
	stats_changed.emit(get_range(), get_health_bonus(), get_health_multiplier())
