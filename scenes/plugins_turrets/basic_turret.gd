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
@export var upgrade_handler: UpgradeHandlerComponent
## Rotation speed (rad/s) for the shooter Visual sprite; 0 or less snaps instantly.
@export var visual_turn_speed: float = 16.0

@export_group("Range Visuals")
@export var range_fill_color: Color = Color(1.0, 0.4, 0.2, 0.12)
@export var range_line_color: Color = Color(1.0, 0.5, 0.2, 0.85)
@export var range_line_width: float = 2.0

## Currently equipped upgrade resources (mirrored from upgrade_handler for UI compatibility).
var upgrades: Array[TurretUpgradeResource] = []

var _fire_timer: float = 0.0
var _base_max_hp: float = 100.0
var _is_selected: bool = false
var _detection_circle: CircleShape2D = null
var _is_powered: bool = false

@onready var tooltip: TooltipComponent = $TooltipComponent if has_node("TooltipComponent") else null
@onready var targetable: TargetableComponent = $TargetableComponent if has_node("TargetableComponent") else null
@onready var visual: Sprite2D = get_node_or_null("Visual") as Sprite2D


## Purpose: connect the turret to its child components (tooltip, drag, enemy targeting, health) and base plugin shield detection.
## Triggered by: Godot, once, when the turret enters the scene tree.
## Mutates: tooltip.stats_provider; targetable (kind = TURRET, targetable on); delegates hurtbox/health/shield_detector to super._ready().
func _ready() -> void:
	super._ready()
	if tooltip:
		tooltip.stats_provider = _get_tooltip_stats
	if has_node("DraggableBody"):
		# Close the upgrade panel only once dragging actually starts (after the 0.5s hold).
		$DraggableBody.drag_started.connect(_on_drag_started)

	if targetable:
		targetable.target_kind = TargetableComponent.TargetKind.TURRET
	if health:
		_base_max_hp = health.max_hp
	if targeting and detection_area:
		targeting.bind(detection_area, self)
	SignalBus.upgrade_panel_toggled.connect(_on_upgrade_panel_toggled)
	SignalBus.turret_upgrades_changed.connect(_on_turret_upgrades_changed)
	if detection_area:
		_init_detection_circle()
		detection_area.area_entered.connect(_on_detection_area_entered)
		detection_area.area_exited.connect(_on_detection_area_exited)
	if upgrade_handler:
		upgrade_handler.base_damage = base_damage
		upgrade_handler.base_interval = base_interval
		upgrade_handler.max_slots = max_slots
		if _detection_circle != null:
			upgrade_handler.base_range = _detection_circle.radius
		upgrade_handler.stats_changed.connect(_on_upgrade_stats_changed)
		upgrade_handler.heal_requested.connect(_on_heal_requested)

	var mount: SocketMountComponent = socket_mount_component if socket_mount_component else get_node_or_null("SocketMountComponent") as SocketMountComponent
	if mount:
		mount.power_changed.connect(_on_power_changed)
		_on_power_changed(true) #mount.is_powered
	else:
		_on_power_changed(false)

	_update_upgrade_visual_frame()


# Callers: Godot Engine (when node exits scene tree).
# Behavior & Mutations: Disconnects SignalBus listeners to prevent dangling calls after turret removal.
func _exit_tree() -> void:
	if SignalBus.upgrade_panel_toggled.is_connected(_on_upgrade_panel_toggled):
		SignalBus.upgrade_panel_toggled.disconnect(_on_upgrade_panel_toggled)
	if SignalBus.turret_upgrades_changed.is_connected(_on_turret_upgrades_changed):
		SignalBus.turret_upgrades_changed.disconnect(_on_turret_upgrades_changed)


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


## Purpose: show or hide the attack range perimeter when this turret is selected in UpgradePanel.
## Triggered by: SignalBus.upgrade_panel_toggled.
## Mutates: _is_selected; queues a redraw.
func _on_upgrade_panel_toggled(is_open: bool, toggled_target: Node) -> void:
	var next_selected: bool = is_open and toggled_target == self
	if next_selected != _is_selected:
		_is_selected = next_selected
		queue_redraw()


## Purpose: refresh the attack range perimeter and upgrade sprite frame when upgrades change on this turret.
## Triggered by: SignalBus.turret_upgrades_changed.
## Mutates: visual.frame; queues a redraw when _is_selected is true.
func _on_turret_upgrades_changed(turret: Node) -> void:
	if turret != self:
		return
	_update_upgrade_visual_frame()
	if _is_selected:
		queue_redraw()


# Callers: BasicTurret._ready, BasicTurret._on_turret_upgrades_changed (scenes/plugins_turrets/basic_turret.gd).
# Behavior & Mutations: Sets visual.frame based on equipped upgrade count, clamped to available spritesheet frames.
func _update_upgrade_visual_frame() -> void:
	if visual == null:
		return
	var upgrade_count := upgrade_handler.equipped.size() if upgrade_handler != null else upgrades.size()
	var max_frame := maxi(visual.hframes * visual.vframes - 1, 0)
	visual.frame = clampi(upgrade_count, 0, max_frame)


## Purpose: draw the semi-transparent attack range fill and perimeter when selected.
## Triggered by: Godot, when queue_redraw() is called.
## Mutates: canvas draw commands.
func _draw() -> void:
	if not _is_selected:
		return
	var r: float = get_range()
	if r <= 0.0:
		return
	draw_circle(Vector2.ZERO, r, range_fill_color)
	draw_arc(Vector2.ZERO, r, 0.0, TAU, 64, range_line_color, range_line_width, true)


## Purpose: reduce the turret's HP by the damage an enemy bullet dealt.
## Triggered by: Hurtbox.damaged, when an enemy projectile hits the turret's Hurtbox.
## Mutates: health.hp (via health.damage).
func _on_hurtbox_damaged(amount: int) -> void:
	if upgrade_handler != null and upgrade_handler.should_deflect_incoming_hit(amount):
		return
	take_damage(float(amount))


func _on_power_changed(powered: bool) -> void:
	_is_powered = powered
	if targetable:
		targetable.set_targetable(powered)
	if hurtbox:
		hurtbox.set_active(powered)


## Purpose: remove the turret when its HP reaches 0.
## Triggered by: Health.died (connected in Plugins._ready()).
## Mutates: targetable (off), then delegates hurtbox cleanup and queue_free() to super._on_died().
func _on_died() -> void:
	if targetable:
		targetable.set_targetable(false)
	super._on_died()


## Purpose: sell/dismantle the turret without running the death path.
## Triggered by: SellComponent.sell() (core/shop_and_currency/sell_component.gd).
## Mutates: targetable (off), then delegates hurtbox cleanup and queue_free() to super.dismantle().
func dismantle() -> void:
	if targetable:
		targetable.set_targetable(false)
	super.dismantle()


## Purpose: drain every equipped upgrade so the seller can return them to the inventory.
## Triggered by: SellComponent.sell(), before dismantle().
## Mutates: upgrade_handler.equipped (via remove_upgrade_at so effects/auras are cleaned up),
##          the mirrored `upgrades` array; emits upgrades_changed. Returns the drained upgrades.
func take_all_upgrades() -> Array:
	var drained: Array = []
	if upgrade_handler != null:
		while not upgrade_handler.equipped.is_empty():
			var removed := upgrade_handler.remove_upgrade_at(upgrade_handler.equipped.size() - 1)
			if removed == null:
				break
			drained.append(removed)
		upgrades = upgrade_handler.equipped
	else:
		drained = upgrades.duplicate()
		upgrades.clear()
	upgrades_changed.emit()
	return drained


## Purpose: give the tooltip the turret's damage and interval text.
## Triggered by: TooltipComponent, through stats_provider.
## Mutates: nothing.
func _get_tooltip_stats() -> Dictionary:
	return {
		"Damage": "%.1f" % get_damage(),
		"Interval": "%.2fs" % get_interval(),
		"Range": "%.0f" % get_range(),
		"Crit": "%.0f%%" % (get_crit_chance() * 100.0),
	}


## Purpose: count time, aim visual toward target, and shoot every time the interval passes while a target is in range.
## Triggered by: Godot, every frame.
## Mutates: _fire_timer, visual.rotation; calls _shoot() when targeting.current_target is valid.
func _process(delta: float) -> void:
	if not _is_powered:
		return
	if targeting == null or targeting.current_target == null or not is_instance_valid(targeting.current_target):
		return

	_aim_visual_toward(_get_target_direction(), delta)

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
func get_damage(_bullet: Bullet = null) -> float:
	if upgrade_handler != null:
		return upgrade_handler.get_damage()
	var total := base_damage
	for upgrade in upgrades:
		total += upgrade.damage_bonus
	return maxf(total, 0.0)


## Purpose: seconds between shots (base minus upgrade reductions, minimum 0.02).
## Triggered by: _process(), _get_tooltip_stats().
## Mutates: nothing.
func get_interval() -> float:
	if upgrade_handler != null:
		return upgrade_handler.get_interval()
	var total := base_interval
	for upgrade in upgrades:
		total -= upgrade.interval_reduction
	return maxf(total, 0.02)


func get_range() -> float:
	if upgrade_handler != null:
		return upgrade_handler.get_range()
	return _detection_circle.radius if _detection_circle != null else 175.0


func get_crit_chance() -> float:
	if upgrade_handler != null:
		return upgrade_handler.get_crit_chance()
	return 0.0


## Purpose: choose the bullet scene (newest upgrade's, else the default).
## Triggered by: _shoot().
## Mutates: nothing.
func get_active_bullet_scene() -> PackedScene:
	if upgrade_handler != null:
		return upgrade_handler.get_active_bullet_scene(default_bullet_scene)
	for i in range(upgrades.size() - 1, -1, -1):
		if upgrades[i].bullet_scene != null:
			return upgrades[i].bullet_scene
	return default_bullet_scene


# ---------------------------------------------------------------------------
# Upgrade Slot Management
# ---------------------------------------------------------------------------

## Purpose: equip an upgrade if compatible and slots allow.
## Triggered by: UpgradePanel (inventory slot click or drag-drop).
## Mutates: upgrades; emits SignalBus.turret_upgrades_changed. Returns true on success.
func add_upgrade(upgrade: PluginUpgradeResource) -> bool:
	if not (upgrade is TurretUpgradeResource):
		return false
	var turret_upg := upgrade as TurretUpgradeResource
	if upgrade_handler != null:
		if not upgrade_handler.try_add_upgrade(turret_upg):
			return false
		upgrades = upgrade_handler.equipped
	else:
		if upgrades.size() >= max_slots:
			return false
		upgrades.append(turret_upg)
	upgrades_changed.emit()
	SignalBus.turret_upgrades_changed.emit(self)
	return true


## Purpose: unequip the first upgrade with the given id.
## Triggered by: external callers.
## Mutates: upgrades (remove); emits SignalBus.turret_upgrades_changed.
func remove_upgrade_by_id(upgrade_id: StringName) -> void:
	if upgrade_handler != null:
		if upgrade_handler.remove_upgrade_by_id(upgrade_id):
			upgrades = upgrade_handler.equipped
			upgrades_changed.emit()
			SignalBus.turret_upgrades_changed.emit(self)
		return
	for i in range(upgrades.size()):
		if upgrades[i].id == upgrade_id:
			upgrades.remove_at(i)
			upgrades_changed.emit()
			SignalBus.turret_upgrades_changed.emit(self)
			return


func get_max_slots() -> int:
	return upgrade_handler.get_max_slots() if upgrade_handler != null else max_slots


func get_ex_upgrade() -> SlotUpgradeResource:
	return upgrade_handler.ex_upgrade if upgrade_handler != null else null


func equip_ex_upgrade(upgrade: SlotUpgradeResource) -> bool:
	if upgrade_handler == null or not upgrade_handler.try_equip_ex_upgrade(upgrade):
		return false
	upgrades_changed.emit()
	SignalBus.turret_upgrades_changed.emit(self)
	return true


func remove_ex_upgrade() -> Array[PluginUpgradeResource]:
	if upgrade_handler == null:
		return []
	var returned := upgrade_handler.remove_ex_upgrade()
	if not returned.is_empty():
		upgrades = upgrade_handler.equipped
		upgrades_changed.emit()
		SignalBus.turret_upgrades_changed.emit(self)
	return returned


## Purpose: unequip the upgrade in a given UI slot.
## Triggered by: UpgradePanel, when an equipment slot is clicked.
## Mutates: upgrades (remove); emits SignalBus.turret_upgrades_changed.
func remove_upgrade_at(slot_index: int) -> void:
	if upgrade_handler != null:
		if upgrade_handler.remove_upgrade_at(slot_index) != null:
			upgrades = upgrade_handler.equipped
			upgrades_changed.emit()
			SignalBus.turret_upgrades_changed.emit(self)
		return
	if slot_index >= 0 and slot_index < upgrades.size():
		upgrades.remove_at(slot_index)
		upgrades_changed.emit()
		SignalBus.turret_upgrades_changed.emit(self)


# ---------------------------------------------------------------------------
# Firing & Targeting
# ---------------------------------------------------------------------------

## Purpose: fire one bullet.
## Triggered by: _process(), each time the interval passes.
## Mutates: adds a bullet to the turret's parent and sets its position, damage and direction.
func _shoot() -> void:
	if targeting != null:
		targeting.reevaluate()
	if targeting == null or targeting.current_target == null or not is_instance_valid(targeting.current_target):
		return

	var bullet_scene := get_active_bullet_scene()
	if not bullet_scene:
		return
	AudioManager.play_sfx(&"bullet", 0.0, randf_range(0.9, 1.1))

	var shot_ctx: ShotContext = null
	var shot_damage: float = get_damage()
	if upgrade_handler != null:
		shot_ctx = upgrade_handler.build_shot_context(targeting.current_target, global_position)
		shot_damage = shot_ctx.damage

	var bullet := bullet_scene.instantiate()
	# Spawn in the turret's parent (e.g. the main level/world) so bullets don't move if the turret is dragged
	var spawn_parent := get_parent() if get_parent() else self
	spawn_parent.add_child(bullet)
	bullet.global_position = global_position

	var dir := _get_target_direction()
	_aim_visual_toward(dir, 0.0, true)
	if bullet is Bullet:
		var typed_bullet := bullet as Bullet
		typed_bullet.hit_hurtbox.connect(_on_bullet_hit)
		typed_bullet.setup(shot_damage, dir, shot_ctx)
	elif bullet.has_method("setup"):
		bullet.setup(shot_damage, dir)


func _on_bullet_hit(hit_box: Hurtbox, shot_ctx: ShotContext) -> void:
	if upgrade_handler != null:
		upgrade_handler.notify_hit(hit_box, shot_ctx)


func _on_upgrade_stats_changed(effective_range: float, health_bonus: float, health_mult: float) -> void:
	if _detection_circle != null:
		_detection_circle.radius = effective_range
	if health != null:
		var old_max := health.max_hp
		var new_max := maxf((_base_max_hp + health_bonus) * health_mult, 1.0)
		health.max_hp = new_max
		var delta := new_max - old_max
		if delta > 0.0:
			health.hp = minf(health.hp + delta, new_max)
		else:
			health.hp = clampf(health.hp, 1.0, new_max)
		health.changed.emit(health.hp, health.max_hp)


func _on_heal_requested(amount: float) -> void:
	if health != null:
		health.heal(amount)


func _init_detection_circle() -> void:
	var col := detection_area.get_node_or_null("CollisionShape2D") as CollisionShape2D
	if col != null and col.shape is CircleShape2D:
		# Duplicate per turret instance so range upgrades never mutate sibling turrets.
		col.shape = col.shape.duplicate()
		_detection_circle = col.shape as CircleShape2D


func _on_detection_area_entered(area: Area2D) -> void:
	if upgrade_handler != null and area is TargetableComponent:
		var targetable_area := area as TargetableComponent
		if targetable_area.target_kind == TargetableComponent.TargetKind.ENEMY:
			upgrade_handler.on_enemy_entered_range(targetable_area)


func _on_detection_area_exited(area: Area2D) -> void:
	if upgrade_handler != null and area is TargetableComponent:
		var targetable_area := area as TargetableComponent
		if targetable_area.target_kind == TargetableComponent.TargetKind.ENEMY:
			upgrade_handler.on_enemy_exited_range(targetable_area)


## Purpose: compute the normalized firing direction toward the current target.
## Triggered by: _process(), _shoot() in basic_turret.gd.
## Mutates: nothing.
func _get_target_direction() -> Vector2:
	if targeting != null and targeting.current_target != null and is_instance_valid(targeting.current_target):
		return (targeting.current_target.global_position - global_position).normalized()
	return Vector2.UP


# Callers: BasicTurret._process, BasicTurret._shoot (scenes/plugins_turrets/basic_turret.gd).
# Behavior & Mutations: Rotates the shooter Visual sprite (barrel pointing UP at 0 rad) toward dir.
func _aim_visual_toward(dir: Vector2, delta: float, instant: bool = false) -> void:
	if visual == null or dir == Vector2.ZERO:
		return
	var target_angle := dir.angle() + PI * 0.5
	if instant or visual_turn_speed <= 0.0:
		visual.rotation = target_angle
	else:
		visual.rotation = lerp_angle(visual.rotation, target_angle, minf(visual_turn_speed * delta, 1.0))
