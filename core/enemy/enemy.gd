class_name Enemy
extends CharacterBody2D
## Thin composer for Enemy entities.
## Validates wiring once at startup and routes signals between components.

signal died(enemy: Enemy)

@export_group("Components")
@export var health: HealthComponent
@export var hunt: HuntComponent
@export var targeting: TargetingComponent
@export var projectile: ProjectileComponent
@export var hurtbox: Hurtbox
@export var detection_area: Area2D
@export var status_effects: StatusEffectComponent
@export var targetable: TargetableComponent

@export_group("Initial Goal")
@export var primary_target: TargetableComponent

@export_group("Visuals")
## Node rotated to face the movement direction; falls back to the first visual child when empty.
@export var visual: Node2D
## Extra rotation so the art points along +X at zero rotation (e.g. PI / 2 for up-facing art).
@export var facing_offset: float = 0.0
## If true, the visual turns toward the current movement direction.
@export var face_movement: bool = true

var _can_take_damage: bool = false
var _can_hunt: bool = false
var _can_target: bool = false
var _can_shoot: bool = false


func _ready() -> void:
	if visual == null:
		visual = _find_visual()
	_validate_wiring()

	if _can_take_damage:
		hurtbox.damaged.connect(health.apply_damage)
		hurtbox.damaged.connect(_on_hurtbox_damaged)
		health.died.connect(_on_died)

	if status_effects != null:
		if _can_take_damage:
			hurtbox.dot_received.connect(status_effects.apply_dot)
			status_effects.dot_tick.connect(health.apply_damage)
		if targetable != null:
			targetable.fire_rate_modifier_changed.connect(status_effects.set_fire_rate_modifier)
		if _can_shoot:
			status_effects.fire_rate_multiplier_changed.connect(projectile.set_interval_multiplier)

	if _can_target:
		targeting.bind(detection_area, self)
		targeting.target_acquired.connect(_on_target_acquired)
		targeting.target_lost.connect(_on_target_lost)

	if primary_target != null:
		set_primary_target(primary_target)


# Callers: Godot Engine (every frame).
# Behavior & Mutations: Rotates the visual to point along the current velocity so enemies face where they move.
func _process(_delta: float) -> void:
	if not face_movement or visual == null or not is_instance_valid(visual):
		return
	if velocity.length_squared() <= 0.01:
		return
	visual.rotation = velocity.angle() + facing_offset


# Callers: Enemy._ready (core/enemy/enemy.gd).
# Behavior & Mutations: Resolves the node to rotate - the "Visual" child if present, else the first sprite or polygon child; no state mutations.
func _find_visual() -> Node2D:
	var named := get_node_or_null("Visual") as Node2D
	if named:
		return named
	for child in get_children():
		if child is Sprite2D or child is AnimatedSprite2D or child is Polygon2D:
			return child as Node2D
	return null


func set_primary_target(target: TargetableComponent) -> void:
	if primary_target != null and primary_target.targetability_changed.is_connected(_on_primary_targetability_changed):
		primary_target.targetability_changed.disconnect(_on_primary_targetability_changed)

	primary_target = target
	if primary_target != null:
		primary_target.targetability_changed.connect(_on_primary_targetability_changed)

	if _can_hunt:
		hunt.set_target(primary_target)
		if _can_target and targeting.current_target != null:
			hunt.stop()


func apply_wave_scaling(
	wave: int,
	damage_growth: float = 1.06,
	armor_per_wave: float = 0.005
) -> void:
	# Waves 1-14 use exact Inspector base stats; scaling starts at Wave 15+.
	var endless_steps := maxi(wave - 14, 0)
	if endless_steps == 0:
		return

	# Gentle linear base-HP ramp for Wave 15+ (+25% base HP per endless wave: W15=1.25x, W20=2.5x).
	var hp_mult := 1.0 + float(endless_steps) * 0.25
	if health != null:
		health.set_max_health(maxi(1, roundi(float(health.max_health) * hp_mult)), true)
	if projectile != null:
		projectile.damage = maxi(1, roundi(float(projectile.damage) * pow(damage_growth, endless_steps)))
	if hurtbox != null and hurtbox.armor_reduction > 0.0:
		hurtbox.set_armor_reduction(hurtbox.armor_reduction + float(endless_steps) * armor_per_wave)


func _validate_wiring() -> void:
	_can_take_damage = health != null and hurtbox != null
	if not _can_take_damage:
		push_error("%s: Missing HealthComponent or Hurtbox; damage intake disabled." % name)

	_can_hunt = hunt != null and hunt.strategy != null
	if not _can_hunt:
		push_error("%s: Missing HuntComponent or HuntStrategy; movement disabled." % name)

	_can_target = targeting != null and targeting.strategy != null and detection_area != null
	if not _can_target:
		push_error("%s: Missing TargetingComponent, TargetingStrategy, or DetectionArea; targeting disabled." % name)

	_can_shoot = projectile != null and projectile.projectile_scene != null and projectile.fire_pattern != null
	if not _can_shoot:
		push_error("%s: Missing ProjectileComponent, projectile_scene, or FirePatternStrategy; shooting disabled." % name)


func _on_target_acquired(target: TargetableComponent) -> void:
	if _can_hunt:
		hunt.stop()
	if _can_shoot:
		projectile.start_firing(target)


func _on_target_lost() -> void:
	if _can_shoot:
		projectile.stop_firing()
	if _can_hunt and primary_target != null and primary_target.is_targetable:
		hunt.resume()


func _on_primary_targetability_changed(is_targetable: bool) -> void:
	if not is_targetable and _can_hunt:
		hunt.stop()


# Caller: Hurtbox.damaged (enemy hurtbox).
# Mutates: nothing here; plays the hit SFX with a random pitch.
func _on_hurtbox_damaged(_amount: int) -> void:
	AudioManager.play_sfx(&"hit", 0.0, randf_range(0.9, 1.1))


## Caller: HealthComponent.died (enemy.tscn).
## Mutates: stops hunt/projectile, emits local died and SignalBus.enemy_died, then frees the enemy.
func _on_died() -> void:
	if _can_hunt:
		hunt.stop()
	if _can_shoot:
		projectile.stop_firing()
	died.emit(self)
	SignalBus.enemy_died.emit(self, health.max_health if health else 0.0)
	queue_free()
