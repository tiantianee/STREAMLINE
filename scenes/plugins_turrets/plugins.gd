class_name Plugins extends Node2D
## Base class for anything mountable in a socket (turrets, shields, ...).
## Owns: shield detection (layer 6) and the take-hit pipeline (shield first, then HP).

## Physics layer 6 ("shield") as a bitmask value.
const SHIELD_LAYER_MASK: int = 1 << 5
## Meta key a ShieldPlugin puts on its protection area so plugins can find the owner.
const SHIELD_PROVIDER_META: StringName = &"shield_provider"

@export var socket_mount_component: SocketMountComponent
## Small Area2D (with a CollisionShape2D) that detects shield areas. Layer/mask are set in code.
@export var shield_detector: Area2D
## Optional sell behaviour. UpgradePanel reads this to show the Sell button and value.
@export var sell_component: SellComponent

@onready var hurtbox: Hurtbox = $Hurtbox if has_node("Hurtbox") else null
@onready var health: Health = $Health if has_node("Health") else null

## Cached load component owned by this plugin (resistance lives on the plugin, not the terminal).
var _power_user: PowerUserComponent = null

## Shield areas currently overlapping this plugin: Area2D -> ShieldPlugin (insertion order = oldest first).
var _shield_sources: Dictionary = {}

## True while at least one shield overlaps this plugin.
var _under_shield_protection: bool:
	get:
		return not _shield_sources.is_empty()


## Caller: Godot, when the plugin enters the tree (subclasses MUST call super._ready()).
## Mutates: shield_detector layer/mask + signals; hurtbox (active on); connects hurtbox.damaged and health.died.
func _ready() -> void:
	if sell_component == null:
		sell_component = get_node_or_null("SellComponent") as SellComponent
	if shield_detector:
		shield_detector.collision_layer = 0
		shield_detector.collision_mask = SHIELD_LAYER_MASK
		shield_detector.area_entered.connect(_on_shield_area_entered)
		shield_detector.area_exited.connect(_on_shield_area_exited)
	if hurtbox:
		hurtbox.set_active(true)
		hurtbox.damaged.connect(_on_hurtbox_damaged)
	if health:
		health.died.connect(_on_died)


## Caller: shield_detector.area_entered (this plugin's scene), when a shield area overlaps.
## Mutates: _shield_sources; tells the provider; emits SignalBus.shield_coverage_changed.
func _on_shield_area_entered(area: Area2D) -> void:
	var provider: Variant = area.get_meta(SHIELD_PROVIDER_META, null)
	if not (provider is ShieldPlugin) or _shield_sources.has(area):
		return
	_shield_sources[area] = provider
	provider.on_plugin_covered(self)
	SignalBus.shield_coverage_changed.emit(self, provider, true)


## Caller: shield_detector.area_exited (this plugin's scene), also fires when the shield is freed.
## Mutates: _shield_sources; tells the provider (if still alive); emits SignalBus.shield_coverage_changed.
func _on_shield_area_exited(area: Area2D) -> void:
	if not _shield_sources.has(area):
		return
	var provider: Variant = _shield_sources[area]
	_shield_sources.erase(area)
	if is_instance_valid(provider):
		provider.on_plugin_uncovered(self)
		SignalBus.shield_coverage_changed.emit(self, provider, false)


## Caller: hurtbox.damaged, when an enemy projectile hits this plugin's Hurtbox.
## Mutates: nothing here; forwards to take_damage().
func _on_hurtbox_damaged(amount: int) -> void:
	take_damage(float(amount))


## Caller: _on_hurtbox_damaged() (plugins.gd); any other damage source later.
## Mutates: shield pools (via provider.absorb_damage) then health.hp with the leftover.
func take_damage(amount: float) -> void:
	var remaining: float = amount
	if _under_shield_protection:
		for provider in _shield_sources.values():
			if not is_instance_valid(provider):
				continue
			remaining = provider.absorb_damage(remaining, self)
			if remaining <= 0.0:
				return
	if health and remaining > 0.0:
		health.damage(remaining)


## Caller: health.died. Subclasses override to add their own cleanup, then call super._on_died().
## Mutates: hurtbox (off); frees the plugin.
func _on_died() -> void:
	if hurtbox:
		hurtbox.set_active(false)
	queue_free()


## Caller: SellComponent.sell() (core/shop_and_currency/sell_component.gd).
## Mutates: hurtbox (off); frees the plugin without running death side effects.
func dismantle() -> void:
	if hurtbox:
		hurtbox.set_active(false)
	queue_free()


## Caller: SellComponent.sell() (core/shop_and_currency/sell_component.gd), before dismantle().
## Mutates: nothing here. Subclasses override to drain and return their equipped upgrades.
func take_all_upgrades() -> Array:
	return []


## Caller: BasicTurret._ready/_on_power_changed, TooltipComponent power readout.
## Mutates: caches socket_mount_component when it was only present in the scene; returns it.
func get_socket_mount() -> SocketMountComponent:
	if socket_mount_component == null:
		socket_mount_component = get_node_or_null("SocketMountComponent") as SocketMountComponent
	return socket_mount_component


## Caller: Terminal.get_mounted_power_users, TooltipComponent power readout.
## Mutates: caches the plugin's own PowerUserComponent on first lookup; returns it.
func get_power_user() -> PowerUserComponent:
	if _power_user == null:
		_power_user = get_node_or_null("PowerUserComponent") as PowerUserComponent
		if _power_user == null:
			for child in get_children():
				if child is PowerUserComponent:
					_power_user = child as PowerUserComponent
					break
	return _power_user


## Caller: TooltipComponent._get_power_stats (core/components/tooltip_component.gd).
## Mutates: nothing. Returns this plugin's own V/I/R readout, falling back to the socket voltage.
func get_power_stats() -> Dictionary:
	var user := get_power_user()
	if user != null:
		return user.get_readout()
	var mount := get_socket_mount()
	if mount == null:
		return {}
	return {
		"Voltage": "%.1f V" % mount.voltage,
		"Resistance": "-",
	}
