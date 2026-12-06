class_name ShieldUpgradeHandlerComponent
extends Node
## Owns equipped ShieldUpgradeResources + EX SlotExpander, enforces rules, computes stats,
## and dispatches reusable ShieldEffect Strategy Resources.

signal upgrades_changed
signal stats_changed(effective_range: float, health_bonus: float, max_shield: float, bullet_resistance: float)
signal self_heal_requested(amount: float)
signal ally_heal_requested(amount: float)
signal equip_rejected(reason: String)

const MAX_BULLET_RESISTANCE: float = 0.95

@export_group("Base Stats")
@export var base_protection: float = 100.0
@export var base_interval: float = 5.0
@export var base_range: float = 500.0
@export var base_max_slots: int = 5

var equipped: Array[ShieldUpgradeResource] = []
var ex_upgrade: SlotUpgradeResource = null

var _slot_states: Array[Dictionary] = []


func get_max_slots() -> int:
	return base_max_slots + (ex_upgrade.bonus_slots if ex_upgrade != null else 0)


func can_equip(upgrade: ShieldUpgradeResource) -> String:
	if upgrade == null:
		return "Invalid shield upgrade."
	if equipped.size() >= get_max_slots():
		return "No empty upgrade slots."

	for existing: ShieldUpgradeResource in equipped:
		if not upgrade.id.is_empty() and existing.id == upgrade.id:
			return "%s is already equipped." % upgrade.display_name
		if not upgrade.exclusive_group.is_empty() and existing.exclusive_group == upgrade.exclusive_group:
			return "Cannot equip more than 1 %s module." % String(upgrade.exclusive_group)
		if upgrade.incompatible_ids.has(existing.id) or existing.incompatible_ids.has(upgrade.id):
			return "%s is incompatible with %s." % [upgrade.display_name, existing.display_name]

	return ""


func try_add_upgrade(upgrade: ShieldUpgradeResource) -> bool:
	var reason := can_equip(upgrade)
	if not reason.is_empty():
		equip_rejected.emit(reason)
		return false
	equipped.append(upgrade)
	_slot_states.append({})
	_emit_changes()
	AudioManager.play_sfx(&"upgrade")
	return true


func remove_upgrade_at(slot_index: int) -> ShieldUpgradeResource:
	if slot_index < 0 or slot_index >= equipped.size():
		return null
	var removed := equipped[slot_index]
	equipped.remove_at(slot_index)
	_slot_states.remove_at(slot_index)
	_emit_changes()
	return removed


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
		returned.append(equipped.pop_back())
		_slot_states.pop_back()

	_emit_changes()
	return returned


# ---------------------------------------------------------------------------
# Effective Stat Calculations
# ---------------------------------------------------------------------------

func get_shield_protection() -> float:
	for u: ShieldUpgradeResource in equipped:
		if u.removes_shield_hp:
			return 0.0
	var total := base_protection
	for u: ShieldUpgradeResource in equipped:
		total += u.shield_protection
	return maxf(total, 0.0)


func get_interval() -> float:
	var total := base_interval
	for u: ShieldUpgradeResource in equipped:
		total -= u.interval_reduction
	return maxf(total, 0.1)


func get_range() -> float:
	var total := base_range
	for u: ShieldUpgradeResource in equipped:
		total += u.radius
	return maxf(total, 10.0)


func get_health_bonus() -> float:
	var total := 0.0
	for u: ShieldUpgradeResource in equipped:
		total += u.health_bonus
	return total


func get_bullet_resistance() -> float:
	var total := 0.0
	for u: ShieldUpgradeResource in equipped:
		total += u.bullet_resistance
	return clampf(total, 0.0, MAX_BULLET_RESISTANCE)


# ---------------------------------------------------------------------------
# ShieldEffect Hook Dispatch
# ---------------------------------------------------------------------------

func tick(delta: float) -> void:
	for slot_idx in range(equipped.size()):
		var upgrade := equipped[slot_idx]
		var slot_state := _slot_states[slot_idx]
		for fx_idx in range(upgrade.effects.size()):
			var fx := upgrade.effects[fx_idx]
			if fx != null:
				fx.on_process(delta, self, _get_fx_state(slot_state, fx_idx))


func compute_post_absorb_shield(incoming_damage: float, current_shield: float) -> float:
	var result := maxf(current_shield - incoming_damage, 0.0)
	for slot_idx in range(equipped.size()):
		var upgrade := equipped[slot_idx]
		var slot_state := _slot_states[slot_idx]
		for fx_idx in range(upgrade.effects.size()):
			var fx := upgrade.effects[fx_idx]
			if fx != null:
				result = maxf(result, fx.on_shield_absorb(incoming_damage, current_shield, _get_fx_state(slot_state, fx_idx)))
	return result


func notify_owner_damaged() -> void:
	for slot_idx in range(equipped.size()):
		var upgrade := equipped[slot_idx]
		var slot_state := _slot_states[slot_idx]
		for fx_idx in range(upgrade.effects.size()):
			var fx := upgrade.effects[fx_idx]
			if fx != null:
				fx.on_owner_damaged(_get_fx_state(slot_state, fx_idx))


func request_self_heal(amount: float) -> void:
	if amount > 0.0:
		self_heal_requested.emit(amount)


func request_ally_heal(amount: float) -> void:
	if amount > 0.0:
		ally_heal_requested.emit(amount)


func _get_fx_state(slot_state: Dictionary, fx_idx: int) -> Dictionary:
	if not slot_state.has(fx_idx):
		slot_state[fx_idx] = {}
	return slot_state[fx_idx] as Dictionary


func _emit_changes() -> void:
	upgrades_changed.emit()
	stats_changed.emit(get_range(), get_health_bonus(), get_shield_protection(), get_bullet_resistance())
