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

var upgrades: Array[ShieldUpgradeResource] = []
var _current_protection: float = 0.0
var _recharge_timer: float = 0.0
var _covered_plugins: Array[Plugins] = []
var _is_selected: bool = false


## Caller: Godot, when the shield plugin enters the scene tree.
## Mutates: protection_area layer/mask/meta, protection_shape radius, _current_protection; connects SignalBus & DraggableBody.
func _ready() -> void:
	_apply_range()
	if Engine.is_editor_hint():
		return
	super._ready()
	_current_protection = get_shield_protection()
	if protection_area:
		protection_area.collision_layer = SHIELD_LAYER_MASK
		protection_area.collision_mask = 0
		protection_area.set_meta(SHIELD_PROVIDER_META, self)
	if has_node("DraggableBody"):
		$DraggableBody.drag_started.connect(_on_drag_started)
	SignalBus.upgrade_panel_toggled.connect(_on_upgrade_panel_toggled)
	SignalBus.shield_hp_changed.emit(self, _current_protection, get_shield_protection())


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
	var total: float = base_protection
	for u in upgrades:
		if u:
			total += u.shield_protection
	return maxf(0.0, total)


## Caller: UpgradePanel._refresh_stats() and ShieldPlugin.absorb_damage().
## Mutates: nothing.
func get_interval() -> float:
	var total: float = interval
	for u in upgrades:
		if u:
			total -= u.interval_reduction
	return maxf(0.1, total)


## Caller: ShieldPlugin._draw() and _apply_range().
## Mutates: nothing.
func get_range() -> float:
	var total: float = range
	for u in upgrades:
		if u:
			total += u.radius
	return maxf(1.0, total)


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

	print("[ShieldPlugin] Current HP: ", _current_protection)
	var absorbed: float = minf(_current_protection, damage)
	_current_protection -= absorbed
	_recharge_timer = get_interval()
	SignalBus.shield_hp_changed.emit(self, _current_protection, get_shield_protection())

	if _current_protection <= 0.0:
		SignalBus.shield_depleted.emit(self)

	return damage - absorbed


## Caller: Godot, every frame.
## Mutates: _recharge_timer, _current_protection, protection_area.monitorable; emits SignalBus shield signals.
func _process(delta: float) -> void:
	if Engine.is_editor_hint():
		return
	var max_prot: float = get_shield_protection()
	if _current_protection >= max_prot:
		return

	_recharge_timer -= delta
	if _recharge_timer <= 0.0:
		_current_protection = max_prot
		SignalBus.shield_restored.emit(self)
		SignalBus.shield_hp_changed.emit(self, _current_protection, max_prot)


## Caller: range setter and _ready() (shield_plugin.gd).
## Mutates: protection_shape.shape.radius.
func _apply_range() -> void:
	if protection_shape and protection_shape.shape is CircleShape2D:
		(protection_shape.shape as CircleShape2D).radius = get_range()
