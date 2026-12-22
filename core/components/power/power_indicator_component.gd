class_name PowerIndicatorComponent
extends Node
## Presentation component: shows an unpowered icon and darkens the parent entity.
## Replaces the visual logic that used to live inside EnergyComponent.

@export_group("Unpowered Indicator")
## Icon displayed when this entity is not powered.
@export var unpowered_icon: Texture2D = preload("uid://vhvvisliw2k8"):
	set(val):
		unpowered_icon = val
		if _sprite:
			_sprite.texture = unpowered_icon
		_schedule_update()
## Local offset from the parent Node2D where the icon is displayed.
@export var unpowered_icon_offset: Vector2 = Vector2(0, -18)
## Scale applied to the icon sprite.
@export var unpowered_icon_scale: Vector2 = Vector2.ONE
## Up-and-down bobbing shader applied to the icon.
@export var unpowered_shader: Shader = preload("res://resources/shaders/bob_icon.gdshader")
## Vertical bobbing amplitude in pixels.
@export var bob_amplitude: float = 3.0
## Vertical bobbing speed in radians per second.
@export var bob_speed: float = 4.0
## If true, only displays the icon once the sibling GridBody is placed.
@export var show_only_when_placed: bool = true
## If true, darkens the parent entity while unpowered and settled.
@export var darken_when_unpowered: bool = true
## Modulate applied to the parent Node2D when unpowered.
@export var unpowered_modulate: Color = Color(0.55, 0.55, 0.6, 1.0)

var _user: PowerUserComponent = null
var _passing: PowerPassingComponent = null
var _has_supply: bool = false
var _grid_body: GridBody = null
var _draggable_body: DraggableBody = null
var _root: Node2D = null
var _sprite: Sprite2D = null
var _update_queued: bool = false


# Callers: Godot Engine (on node ready).
# Behavior & Mutations: Resolves power siblings, builds the icon, and connects SignalBus power signals.
func _ready() -> void:
	_resolve_siblings()
	_setup_indicator()
	if _user and not SignalBus.power_user_changed.is_connected(_on_power_user_changed):
		SignalBus.power_user_changed.connect(_on_power_user_changed)
	if _passing and not SignalBus.power_node_voltage_changed.is_connected(_on_power_node_voltage_changed):
		SignalBus.power_node_voltage_changed.connect(_on_power_node_voltage_changed)
	_schedule_update()


# Callers: Godot Engine (when node exits scene tree).
# Behavior & Mutations: Disconnects SignalBus listeners and frees the icon overlay.
func _exit_tree() -> void:
	if SignalBus.power_user_changed.is_connected(_on_power_user_changed):
		SignalBus.power_user_changed.disconnect(_on_power_user_changed)
	if SignalBus.power_node_voltage_changed.is_connected(_on_power_node_voltage_changed):
		SignalBus.power_node_voltage_changed.disconnect(_on_power_node_voltage_changed)
	if _root and is_instance_valid(_root):
		_root.queue_free()
	_root = null
	_sprite = null


# Callers: PowerIndicatorComponent._ready (core/components/power/power_indicator_component.gd).
# Behavior & Mutations: Finds sibling user/passing/supply, GridBody and DraggableBody once.
func _resolve_siblings() -> void:
	var parent := get_parent()
	if parent == null:
		return
	_grid_body = parent.get_node_or_null("GridBody") as GridBody
	_draggable_body = parent.get_node_or_null("DraggableBody") as DraggableBody
	for child in parent.get_children():
		if child is PowerUserComponent:
			_user = child as PowerUserComponent
		elif child is PowerPassingComponent:
			_passing = child as PowerPassingComponent
		elif child is PowerSupplyComponent:
			_has_supply = true
		elif _grid_body == null and child is GridBody:
			_grid_body = child as GridBody
		elif _draggable_body == null and child is DraggableBody:
			_draggable_body = child as DraggableBody


# Callers: PowerIndicatorComponent._ready (core/components/power/power_indicator_component.gd).
# Behavior & Mutations: Creates the icon overlay Node2D + Sprite2D with the bobbing shader.
func _setup_indicator() -> void:
	var parent_2d := get_parent() as Node2D
	if parent_2d == null:
		return

	_root = Node2D.new()
	_root.name = "_UnpoweredIndicator"
	_root.z_index = 3
	_root.position = unpowered_icon_offset
	_root.visible = false

	_sprite = Sprite2D.new()
	_sprite.name = "Icon"
	_sprite.texture = unpowered_icon
	_sprite.scale = unpowered_icon_scale
	if unpowered_shader:
		var mat := ShaderMaterial.new()
		mat.shader = unpowered_shader
		mat.set_shader_parameter("amplitude", bob_amplitude)
		mat.set_shader_parameter("speed", bob_speed)
		_sprite.material = mat

	_root.add_child(_sprite)
	# Defer add_child in case the parent is still setting up children during _ready().
	parent_2d.add_child.call_deferred(_root)


# Callers: SignalBus.power_user_changed (_global/signal_bus.gd).
# Behavior & Mutations: Queues an indicator refresh when the event belongs to this entity's user.
func _on_power_user_changed(user: Node, _is_powered: bool, _voltage: float, _current: float, _power: float) -> void:
	if user != _user:
		return
	_schedule_update()


# Callers: SignalBus.power_node_voltage_changed (_global/signal_bus.gd).
# Behavior & Mutations: Queues an indicator refresh when the event belongs to this entity's passing component.
func _on_power_node_voltage_changed(passing: Node, _voltage: float) -> void:
	if passing != _passing:
		return
	_schedule_update()


# Callers: _ready, icon setter, power signals.
# Behavior & Mutations: Coalesces refreshes into one deferred call per frame.
func _schedule_update() -> void:
	if _update_queued or not is_inside_tree():
		return
	_update_queued = true
	call_deferred("_flush_update")


# Callers: PowerIndicatorComponent._schedule_update (deferred).
# Behavior & Mutations: Clears the queue flag and refreshes the indicator.
func _flush_update() -> void:
	_update_queued = false
	_update_indicator()


# Callers: PowerIndicatorComponent._flush_update (core/components/power/power_indicator_component.gd).
# Behavior & Mutations: Shows/darkens based on power state, placement and dragging.
func _update_indicator() -> void:
	if _root == null or not is_instance_valid(_root):
		return
	if _sprite:
		_sprite.texture = unpowered_icon
		_sprite.scale = unpowered_icon_scale
	_root.position = unpowered_icon_offset

	var is_powered := _is_powered()
	var is_unpowered := not is_powered
	var is_placed := _grid_body == null or _grid_body.placed
	var is_dragging := _draggable_body != null and _draggable_body.is_dragging()
	var settled := is_placed and not is_dragging

	var show_icon := unpowered_icon != null and is_unpowered and not is_dragging
	if show_only_when_placed:
		show_icon = show_icon and is_placed
	_root.visible = show_icon

	if darken_when_unpowered:
		var parent_2d := get_parent() as Node2D
		if parent_2d:
			var should_darken := is_unpowered and settled
			if should_darken:
				parent_2d.modulate = unpowered_modulate
				_root.modulate = Color(
					1.0 / maxf(unpowered_modulate.r, 0.01),
					1.0 / maxf(unpowered_modulate.g, 0.01),
					1.0 / maxf(unpowered_modulate.b, 0.01),
					1.0 / maxf(unpowered_modulate.a, 0.01)
				)
			else:
				parent_2d.modulate = Color.WHITE
				_root.modulate = Color.WHITE


# Callers: PowerIndicatorComponent._update_indicator (core/components/power/power_indicator_component.gd).
# Behavior & Mutations: Returns true when a supply, powered user, or energized passing component exists.
func _is_powered() -> bool:
	if _has_supply:
		return true
	if _user:
		return _user.is_powered
	if _passing:
		return _passing.node_voltage > 0.0
	return false
