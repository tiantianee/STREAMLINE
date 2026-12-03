class_name BasicTurret extends Node2D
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

## Currently equipped upgrade resources (newest at the end of the array).
var upgrades: Array[TurretUpgradeResource] = []

var _fire_timer: float = 0.0

@onready var tooltip: TooltipComponent = $TooltipComponent if has_node("TooltipComponent") else null


func _ready() -> void:
	if tooltip:
		tooltip.stats_provider = _get_tooltip_stats
	if has_node("DraggableBody"):
		# Close the upgrade panel only once dragging actually starts (after the 0.5s hold).
		$DraggableBody.drag_started.connect(_on_drag_started)


## Entry point called by InteractComponent when the player interacts with this turret.
func start_interaction() -> void:
	SignalBus.upgradable_clicked.emit(self)


func _on_drag_started() -> void:
	SignalBus.upgrade_panel_toggled.emit(false, self)


func _get_tooltip_stats() -> Dictionary:
	return {
		"Damage": "%.1f" % get_damage(),
		"Interval": "%.2fs" % get_interval(),
	}


func _process(delta: float) -> void:
	_fire_timer += delta
	var current_interval := get_interval()

	if _fire_timer >= current_interval:
		_fire_timer -= current_interval
		_shoot()


# ---------------------------------------------------------------------------
# Stat & Bullet Calculations
# ---------------------------------------------------------------------------

## Calculates total damage from base_damage plus all equipped upgrades.
func get_damage() -> float:
	var total := base_damage
	for upgrade in upgrades:
		total += upgrade.damage_bonus
	return maxf(total, 0.0)


## Calculates shot interval from base_interval minus upgrade reductions (clamped to >= 0.05s).
func get_interval() -> float:
	var total := base_interval
	for upgrade in upgrades:
		total -= upgrade.interval_reduction
	return maxf(total, 0.05)


## Returns the newest upgrade's bullet_scene, or falls back to default_bullet_scene.
func get_active_bullet_scene() -> PackedScene:
	for i in range(upgrades.size() - 1, -1, -1):
		if upgrades[i].bullet_scene != null:
			return upgrades[i].bullet_scene
	return default_bullet_scene


# ---------------------------------------------------------------------------
# Upgrade Slot Management
# ---------------------------------------------------------------------------

## Equips a new upgrade plugin to this turret.
func add_upgrade(upgrade: TurretUpgradeResource) -> void:
	if not upgrade:
		return
	upgrades.append(upgrade)
	SignalBus.turret_upgrades_changed.emit(self)


## Removes the first equipped upgrade matching the given id.
func remove_upgrade_by_id(upgrade_id: StringName) -> void:
	for i in range(upgrades.size()):
		if upgrades[i].id == upgrade_id:
			upgrades.remove_at(i)
			SignalBus.turret_upgrades_changed.emit(self)
			return


## Removes an upgrade at a specific UI slot index.
func remove_upgrade_at(slot_index: int) -> void:
	if slot_index >= 0 and slot_index < upgrades.size():
		upgrades.remove_at(slot_index)
		SignalBus.turret_upgrades_changed.emit(self)


# ---------------------------------------------------------------------------
# Firing & Targeting
# ---------------------------------------------------------------------------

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
		bullet.setup(get_damage(), dir)


## Returns firing direction based on target_priority (defaults to North until enemies exist).
func _get_target_direction() -> Vector2:
	# TODO: Query enemies when enemy system is added, sorted by target_priority.
	return Vector2.UP
