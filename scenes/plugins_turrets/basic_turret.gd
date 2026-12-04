class_name BasicTurret extends Plugins
## General-purpose turret whose stats and projectiles are modified by TurretUpgradeData plugins.

signal upgrades_changed

enum TargetPriority {
	STRONGEST,
	WEAKEST,
	RANDOM,
}

@export_group("Base Stats")
## Base damage dealt per shot (1.0 damage at 1.0s interval = 1 DPS baseline).
@export var base_damage: float = 1.0
## Base time in seconds between shots.
@export var base_interval: float = 1.0
## Fallback projectile used when no equipped upgrade overrides bullet_scene.
@export var default_bullet_scene: PackedScene
## Maximum amount of upgradables
@export var max_slots: int = 5

@export_group("Targeting")
@export var target_priority: TargetPriority = TargetPriority.STRONGEST
@export var targeting: TargetingComponent
@export var detection_area: Area2D

## Currently equipped upgrade resources (newest at the end of the array).
var upgrades: Array[TurretUpgradeResource] = []

var _fire_timer: float = 0.0

@onready var tooltip: TooltipComponent = $TooltipComponent if has_node("TooltipComponent") else null
@onready var targetable: TargetableComponent = $TargetableComponent if has_node("TargetableComponent") else null
@onready var hurtbox: Hurtbox = $Hurtbox if has_node("Hurtbox") else null
@onready var health: Health = $Health if has_node("Health") else null


## Purpose: connect the turret to its child components (tooltip, drag, enemy targeting, health).
## Triggered by: Godot, once, when the turret enters the scene tree.
## Mutates: tooltip.stats_provider; targetable (kind = TURRET, targetable on); hurtbox (active on).
func _ready() -> void:
	if tooltip:
		tooltip.stats_provider = _get_tooltip_stats
	if has_node("DraggableBody"):
		# Close the upgrade panel only once dragging actually starts (after the 0.5s hold).
		$DraggableBody.drag_started.connect(_on_drag_started)

	if targetable:
		targetable.target_kind = TargetableComponent.TargetKind.TURRET
		targetable.set_targetable(true)
	if hurtbox:
		hurtbox.set_active(true)
		hurtbox.damaged.connect(_on_hurtbox_damaged)
	if health:
		health.died.connect(_on_died)
	if targeting and detection_area:
		targeting.bind(detection_area, self)


## Purpose: open (or close) the upgrade panel for this turret.
## Triggered by: InteractComponent, when the turret is clicked.
## Mutates: nothing here; emits SignalBus.upgradable_clicked.
func start_interaction() -> void:
	SignalBus.upgradable_clicked.emit(self)


## Purpose: close the upgrade panel when a drag starts.
## Triggered by: DraggableBody.drag_started.
## Mutates: nothing here; emits SignalBus.upgrade_panel_toggled(false).
func _on_drag_started() -> void:
	SignalBus.upgrade_panel_toggled.emit(false, self)


## Purpose: reduce the turret's HP by the damage an enemy bullet dealt.
## Triggered by: Hurtbox.damaged, when an enemy projectile hits the turret's Hurtbox.
## Mutates: health.hp (via health.damage).
func _on_hurtbox_damaged(amount: int) -> void:
	if health:
		health.damage(float(amount))


## Purpose: remove the turret when its HP reaches 0.
## Triggered by: Health.died.
## Mutates: targetable (off), hurtbox (off), then frees the turret.
func _on_died() -> void:
	if targetable:
		targetable.set_targetable(false)
	if hurtbox:
		hurtbox.set_active(false)
	queue_free()


## Purpose: give the tooltip the turret's damage and interval text.
## Triggered by: TooltipComponent, through stats_provider.
## Mutates: nothing.
func _get_tooltip_stats() -> Dictionary:
	return {
		"Damage": "%.1f" % get_damage(),
		"Interval": "%.2fs" % get_interval(),
	}


## Purpose: count time and shoot every time the interval passes while a target is in range.
## Triggered by: Godot, every frame.
## Mutates: _fire_timer; calls _shoot() when targeting.current_target is valid.
func _process(delta: float) -> void:
	if targeting == null or targeting.current_target == null or not is_instance_valid(targeting.current_target):
		return

	_fire_timer += delta
	var current_interval := get_interval()

	if _fire_timer >= current_interval:
		_fire_timer -= current_interval
		_shoot()


# ---------------------------------------------------------------------------
# Stat & Bullet Calculations
# ---------------------------------------------------------------------------

## Purpose: total damage per shot (base + upgrade bonuses, minimum 0).
## Triggered by: _shoot(), _get_tooltip_stats().
## Mutates: nothing.
func get_damage(bullet: Bullet = null) -> float:
	var bullet_base_damage = 1
	if bullet:
		bullet_base_damage = bullet.damage
	var total : float = base_damage + bullet_base_damage
	for upgrade in upgrades:
		total += upgrade.damage_bonus
	return maxf(total, 0.0)


## Purpose: seconds between shots (base minus upgrade reductions, minimum 0.05).
## Triggered by: _process(), _get_tooltip_stats().
## Mutates: nothing.
func get_interval() -> float:
	var total := base_interval
	for upgrade in upgrades:
		total -= upgrade.interval_reduction
	return maxf(total, 0.05)


## Purpose: choose the bullet scene (newest upgrade's, else the default).
## Triggered by: _shoot().
## Mutates: nothing.
func get_active_bullet_scene() -> PackedScene:
	for i in range(upgrades.size() - 1, -1, -1):
		if upgrades[i].bullet_scene != null:
			return upgrades[i].bullet_scene
	return default_bullet_scene


# ---------------------------------------------------------------------------
# Upgrade Slot Management
# ---------------------------------------------------------------------------

## Purpose: equip an upgrade.
## Triggered by: UpgradePanel (inventory slot click or drag-drop).
## Mutates: upgrades (append); emits SignalBus.turret_upgrades_changed.
func add_upgrade(upgrade: TurretUpgradeResource) -> void:
	if not upgrade:
		return
	upgrades.append(upgrade)
	SignalBus.turret_upgrades_changed.emit(self)


## Purpose: unequip the first upgrade with the given id.
## Triggered by: nothing yet (unused).
## Mutates: upgrades (remove); emits SignalBus.turret_upgrades_changed.
func remove_upgrade_by_id(upgrade_id: StringName) -> void:
	for i in range(upgrades.size()):
		if upgrades[i].id == upgrade_id:
			upgrades.remove_at(i)
			SignalBus.turret_upgrades_changed.emit(self)
			return


## Purpose: unequip the upgrade in a given UI slot.
## Triggered by: UpgradePanel, when an equipment slot is clicked.
## Mutates: upgrades (remove); emits SignalBus.turret_upgrades_changed.
func remove_upgrade_at(slot_index: int) -> void:
	if slot_index >= 0 and slot_index < upgrades.size():
		upgrades.remove_at(slot_index)
		SignalBus.turret_upgrades_changed.emit(self)


# ---------------------------------------------------------------------------
# Firing & Targeting
# ---------------------------------------------------------------------------

## Purpose: fire one bullet.
## Triggered by: _process(), each time the interval passes.
## Mutates: adds a bullet to the turret's parent and sets its position, damage and direction.
func _shoot() -> void:
	var bullet_scene := get_active_bullet_scene()
	if not bullet_scene:
		return

	var bullet := bullet_scene.instantiate()
	# Spawn in the turret's parent (e.g. the main level/world) so bullets don't move if the turret is dragged
	var spawn_parent := get_parent() if get_parent() else self
	spawn_parent.add_child(bullet)
	bullet.global_position = global_position

	var dir := _get_target_direction()
	if bullet.has_method("setup"):
		bullet.setup(get_damage(bullet), dir)


## Purpose: compute the normalized firing direction toward the current target.
## Triggered by: _shoot() in basic_turret.gd.
## Mutates: nothing.
func _get_target_direction() -> Vector2:
	if targeting != null and targeting.current_target != null and is_instance_valid(targeting.current_target):
		return (targeting.current_target.global_position - global_position).normalized()
	return Vector2.UP
