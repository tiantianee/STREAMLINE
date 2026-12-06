@tool
class_name ShieldPlugin extends Plugins
## Mountable shield plugin that projects a layer-6 protection area and absorbs damage for covered plugins.

@export var base_protection: float = 100.0
@export var interval: float = 30.0
@export var range: float = 500.0:
	set(value):
		range = value
		_apply_range()
		queue_redraw()
@export var max_slots: int = 5

@export_group("Perimeter Visuals")
@export var perimeter_fill_color: Color = Color(0.2, 0.7, 1.0, 0.15)
@export var perimeter_line_color: Color = Color(0.2, 0.85, 1.0, 0.9)
@export var perimeter_line_width: float = 2.0

@export var protection_area: Area2D
@export var protection_shape: CollisionShape2D
@export var upgrade_handler: ShieldUpgradeHandlerComponent

@onready var visual: Sprite2D = get_node_or_null("Visual") as Sprite2D

var upgrades: Array[ShieldUpgradeResource] = []
var _current_protection: float = 0.0
var _recharge_timer: float = 0.0
var _covered_plugins: Array[Plugins] = []
var _is_selected: bool = false
var _base_max_hp: float = 100.0


## Caller: Godot, when the shield plugin enters the scene tree.
## Mutates: protection_area layer/mask/meta, protection_shape radius, _current_protection; connects SignalBus & DraggableBody.
func _ready() -> void:
	_apply_range()
	if Engine.is_editor_hint():
		return
	super._ready()
	if protection_shape and protection_shape.shape is CircleShape2D:
		protection_shape.shape = protection_shape.shape.duplicate()
	if health:
		_base_max_hp = health.max_hp
	if upgrade_handler:
		upgrade_handler.base_protection = base_protection
		upgrade_handler.base_interval = interval
		upgrade_handler.base_range = range
		upgrade_handler.base_max_slots = max_slots
		upgrade_handler.stats_changed.connect(_on_upgrade_stats_changed)
		upgrade_handler.self_heal_requested.connect(_on_self_heal_requested)
		upgrade_handler.ally_heal_requested.connect(_on_ally_heal_requested)
	_current_protection = get_shield_protection()
	if protection_area:
		protection_area.collision_layer = SHIELD_LAYER_MASK
		protection_area.collision_mask = 0
		protection_area.input_pickable = false
		protection_area.set_meta(SHIELD_PROVIDER_META, self)
	if has_node("DraggableBody"):
		$DraggableBody.drag_started.connect(_on_drag_started)
	SignalBus.upgrade_panel_toggled.connect(_on_upgrade_panel_toggled)
	SignalBus.turret_upgrades_changed.connect(_on_turret_upgrades_changed)
	_update_upgrade_visual_frame()
	SignalBus.shield_hp_changed.emit(self, _current_protection, get_shield_protection())


## Caller: Godot, when the shield plugin exits the scene tree.
## Mutates: disconnects SignalBus listeners so freed shields are not called.
func _exit_tree() -> void:
	if SignalBus.upgrade_panel_toggled.is_connected(_on_upgrade_panel_toggled):
		SignalBus.upgrade_panel_toggled.disconnect(_on_upgrade_panel_toggled)
	if SignalBus.turret_upgrades_changed.is_connected(_on_turret_upgrades_changed):
		SignalBus.turret_upgrades_changed.disconnect(_on_turret_upgrades_changed)


## Caller: InteractComponent, when the shield plugin is clicked.
## Mutates: nothing here; emits SignalBus.upgradable_clicked.
func start_interaction() -> void:
	SignalBus.upgradable_clicked.emit(self)


## Caller: DraggableBody.drag_started (shield_plugin.tscn).
## Mutates: nothing here; emits SignalBus.upgrade_panel_toggled(false, self).
func _on_drag_started() -> void:
	SignalBus.upgrade_panel_toggled.emit(false, self)


## Caller: SignalBus.upgrade_panel_toggled.
## Mutates: _is_selected; queues a redraw to show/hide the perimeter.
func _on_upgrade_panel_toggled(is_open: bool, toggled_target: Node) -> void:
	var next_selected: bool = is_open and toggled_target == self
	if next_selected != _is_selected:
		_is_selected = next_selected
		queue_redraw()


## Caller: SignalBus.turret_upgrades_changed (emitted by ShieldPlugin add/remove/equip/unequip).
## Mutates: Visual.frame when the changed target is this shield.
func _on_turret_upgrades_changed(changed_target: Node) -> void:
	if changed_target != self:
		return
	_update_upgrade_visual_frame()


## Caller: ShieldPlugin._ready(), ShieldPlugin._on_turret_upgrades_changed().
## Mutates: Visual.frame based on the equipped upgrade count, clamped to available frames.
func _update_upgrade_visual_frame() -> void:
	if visual == null:
		return
	var upgrade_count := upgrade_handler.equipped.size() if upgrade_handler != null else upgrades.size()
	var max_frame := maxi(visual.hframes * visual.vframes - 1, 0)
	visual.frame = clampi(upgrade_count, 0, max_frame)


## Caller: Godot, when queue_redraw() is called.
## Mutates: canvas draw commands (semi-transparent fill + colored perimeter).
func _draw() -> void:
	if not _is_selected:
		return
	var r: float = get_range()
	draw_circle(Vector2.ZERO, r, perimeter_fill_color)
	draw_arc(Vector2.ZERO, r, 0.0, TAU, 64, perimeter_line_color, perimeter_line_width, true)


## Caller: SellComponent.sell() (core/shop_and_currency/sell_component.gd), before dismantle().
## Mutates: `upgrades` (cleared); returns the drained shield upgrades for the inventory.
func take_all_upgrades() -> Array:
	var drained: Array = upgrades.duplicate()
	upgrades.clear()
	return drained


## Caller: UpgradePanel._refresh_stats() and ShieldPlugin._ready()/_process().
## Mutates: nothing.
func get_shield_protection() -> float:
	if upgrade_handler != null:
		return upgrade_handler.get_shield_protection()
	var total: float = base_protection
	for u in upgrades:
		if u:
			total += u.shield_protection
	return maxf(0.0, total)


## Caller: UpgradePanel._refresh_stats() and ShieldPlugin.absorb_damage().
## Mutates: nothing.
func get_interval() -> float:
	if upgrade_handler != null:
		return upgrade_handler.get_interval()
	var total: float = interval
	for u in upgrades:
		if u:
			total -= u.interval_reduction
	return maxf(0.1, total)


## Caller: ShieldPlugin._draw() and _apply_range().
## Mutates: nothing.
func get_range() -> float:
	if upgrade_handler != null:
		return upgrade_handler.get_range()
	var total: float = range
	for u in upgrades:
		if u:
			total += u.radius
	return maxf(1.0, total)


func get_max_slots() -> int:
	return upgrade_handler.get_max_slots() if upgrade_handler != null else max_slots


func get_ex_upgrade() -> SlotUpgradeResource:
	return upgrade_handler.ex_upgrade if upgrade_handler != null else null


func add_upgrade(upgrade: PluginUpgradeResource) -> bool:
	if not (upgrade is ShieldUpgradeResource):
		return false
	var shield_upg := upgrade as ShieldUpgradeResource
	if upgrade_handler != null:
		if not upgrade_handler.try_add_upgrade(shield_upg):
			return false
		upgrades = upgrade_handler.equipped
	else:
		if upgrades.size() >= max_slots:
			return false
		upgrades.append(shield_upg)
	SignalBus.turret_upgrades_changed.emit(self)
	return true


func remove_upgrade_at(slot_index: int) -> void:
	if upgrade_handler != null:
		if upgrade_handler.remove_upgrade_at(slot_index) != null:
			upgrades = upgrade_handler.equipped
			SignalBus.turret_upgrades_changed.emit(self)
		return
	if slot_index >= 0 and slot_index < upgrades.size():
		upgrades.remove_at(slot_index)
		SignalBus.turret_upgrades_changed.emit(self)


func equip_ex_upgrade(upgrade: SlotUpgradeResource) -> bool:
	if upgrade_handler == null or not upgrade_handler.try_equip_ex_upgrade(upgrade):
		return false
	SignalBus.turret_upgrades_changed.emit(self)
	return true


func remove_ex_upgrade() -> Array[PluginUpgradeResource]:
	if upgrade_handler == null:
		return []
	var returned := upgrade_handler.remove_ex_upgrade()
	if not returned.is_empty():
		upgrades = upgrade_handler.equipped
		SignalBus.turret_upgrades_changed.emit(self)
	return returned


func _on_hurtbox_damaged(amount: int) -> void:
	if upgrade_handler != null:
		upgrade_handler.notify_owner_damaged()
	super._on_hurtbox_damaged(amount)


## Caller: Plugins._on_shield_area_entered() (plugins.gd), when a plugin enters protection_area.
## Mutates: _covered_plugins.
func on_plugin_covered(plugin: Plugins) -> void:
	if not _covered_plugins.has(plugin):
		_covered_plugins.append(plugin)


## Caller: Plugins._on_shield_area_exited() (plugins.gd), when a plugin leaves protection_area or is freed.
## Mutates: _covered_plugins.
func on_plugin_uncovered(plugin: Plugins) -> void:
	_covered_plugins.erase(plugin)


## Caller: Plugins.take_damage() (plugins.gd), when a covered plugin takes damage.
## Mutates: _current_protection, _recharge_timer, protection_area.monitorable; emits SignalBus shield signals.
func absorb_damage(damage: float, _taken_by: Plugins) -> float:
	if _current_protection <= 0.0 or damage <= 0.0:
		return damage

	var prev_protection := _current_protection
	var next_protection := maxf(prev_protection - damage, 0.0)
	if upgrade_handler != null:
		next_protection = upgrade_handler.compute_post_absorb_shield(damage, prev_protection)
	var absorbed: float = maxf(prev_protection - next_protection, 0.0)
	# If a shield floor (e.g. Contingency Module) prevented depletion, all damage was absorbed.
	var leftover: float = 0.0 if (next_protection > 0.0) else maxf(damage - prev_protection, 0.0)

	_current_protection = next_protection
	_recharge_timer = get_interval()
	SignalBus.shield_hp_changed.emit(self, _current_protection, get_shield_protection())

	if _current_protection <= 0.0:
		SignalBus.shield_depleted.emit(self)

	return leftover


## Caller: Godot, every frame.
## Mutates: _recharge_timer, _current_protection; ticks upgrade_handler effects.
func _process(delta: float) -> void:
	if Engine.is_editor_hint():
		return
	if upgrade_handler != null:
		upgrade_handler.tick(delta)

	var max_prot: float = get_shield_protection()
	if max_prot <= 0.0 or _current_protection >= max_prot:
		return

	_recharge_timer -= delta
	if _recharge_timer <= 0.0:
		_current_protection = max_prot
		SignalBus.shield_restored.emit(self)
		SignalBus.shield_hp_changed.emit(self, _current_protection, max_prot)


func _on_upgrade_stats_changed(effective_range: float, health_bonus: float, max_shield: float, bullet_res: float) -> void:
	_apply_range()
	queue_redraw()
	if hurtbox != null:
		hurtbox.set_armor_reduction(bullet_res)
	if health != null:
		var old_max := health.max_hp
		var new_max := maxf(_base_max_hp + health_bonus, 1.0)
		health.max_hp = new_max
		var delta := new_max - old_max
		if delta > 0.0:
			health.hp = minf(health.hp + delta, new_max)
		else:
			health.hp = clampf(health.hp, 1.0, new_max)
		health.changed.emit(health.hp, health.max_hp)
	_current_protection = minf(_current_protection, max_shield)
	SignalBus.shield_hp_changed.emit(self, _current_protection, max_shield)


func _on_self_heal_requested(amount: float) -> void:
	if health != null:
		health.heal(amount)


func _on_ally_heal_requested(amount: float) -> void:
	for plugin: Plugins in _covered_plugins:
		if is_instance_valid(plugin) and plugin != self and plugin.health != null:
			plugin.health.heal(amount)


## Caller: range setter and _ready() (shield_plugin.gd).
## Mutates: protection_shape.shape.radius.
func _apply_range() -> void:
	if protection_shape and protection_shape.shape is CircleShape2D:
		(protection_shape.shape as CircleShape2D).radius = get_range()
