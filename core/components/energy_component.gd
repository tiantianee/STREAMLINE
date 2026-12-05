class_name EnergyComponent extends Node
## Holds an entity's electrical current state and calculates power consumption/pass-through.
## Does NOT reference the grid directly; PowerNetwork writes charges into this component.

signal charge_changed(strength: int)

const DIR_UP: int = 1
const DIR_RIGHT: int = 2
const DIR_DOWN: int = 4
const DIR_LEFT: int = 8
const DIR_ALL: int = 15

@export var source_strength: int = 0
## Whether this entity conducts electricity (e.g. closed lever = true, open lever = false).
@export var conducts: bool = true
## Power consumed/dropped by this entity (e.g. number of active plugins).
@export var drop: int = 0
## Cardinal directions this entity can send/receive power through (all 4 sides by default).
@export_flags("Up:1", "Right:2", "Down:4", "Left:8") var connection_mask: int = DIR_ALL

@export_group("Unpowered Indicator")
## Icon displayed when this EnergyComponent is not powered (charge <= 0).
@export var unpowered_icon: Texture2D = preload("uid://vhvvisliw2k8"):
	set(val):
		unpowered_icon = val
		if _unpowered_sprite:
			_unpowered_sprite.texture = unpowered_icon
		_schedule_indicator_update()
## Local offset from the parent Node2D where the unpowered icon is displayed.
@export var unpowered_icon_offset: Vector2 = Vector2(0, -18)
## Scale applied to the unpowered icon sprite.
@export var unpowered_icon_scale: Vector2 = Vector2.ONE
## Up-and-down bobbing shader applied to the unpowered icon.
@export var unpowered_shader: Shader = preload("res://resources/shaders/bob_icon.gdshader")
## Vertical bobbing amplitude in pixels.
@export var bob_amplitude: float = 3.0
## Vertical bobbing speed in radians per second.
@export var bob_speed: float = 4.0
## If true, only displays the unpowered icon once the sibling GridBody is placed on GridWorld.
@export var show_only_when_placed: bool = true
## If true, darkens the parent entity's modulate while unpowered, placed, and not being dragged.
@export var darken_when_unpowered: bool = true
## Modulate color applied to the parent Node2D when unpowered.
@export var unpowered_modulate: Color = Color(0.55, 0.55, 0.6, 1.0)

## Current electrical charge received from the network (written by PowerNetwork only).
var charge: int = 0

var _grid_body: GridBody = null
var _draggable_body: DraggableBody = null
var _unpowered_root: Node2D = null
var _unpowered_sprite: Sprite2D = null
var _indicator_update_queued: bool = false


# Callers: Godot Engine (on node ready).
# Behavior & Mutations: Registers in "energy" group, binds sibling GridBody/DraggableBody signals, creates unpowered icon, and schedules indicator update.
func _ready() -> void:
	add_to_group("energy")
	_bind_grid_body()
	_bind_draggable_body()
	_setup_unpowered_indicator()
	_schedule_indicator_update()


# Callers: Godot Engine (when node exits scene tree).
# Behavior & Mutations: Removes from "energy" group, disconnects GridBody signals, and frees the unpowered indicator node.
func _exit_tree() -> void:
	remove_from_group("energy")
	if _grid_body and is_instance_valid(_grid_body):
		if _grid_body.placed_in_grid.is_connected(_on_grid_placement_changed):
			_grid_body.placed_in_grid.disconnect(_on_grid_placement_changed)
		if _grid_body.removed_from_grid.is_connected(_on_grid_placement_changed):
			_grid_body.removed_from_grid.disconnect(_on_grid_placement_changed)
	if _draggable_body and is_instance_valid(_draggable_body):
		if _draggable_body.drag_started.is_connected(_on_drag_started):
			_draggable_body.drag_started.disconnect(_on_drag_started)
		if _draggable_body.drag_ended.is_connected(_on_drag_ended):
			_draggable_body.drag_ended.disconnect(_on_drag_ended)
	if _unpowered_root and is_instance_valid(_unpowered_root):
		_unpowered_root.queue_free()
	_unpowered_root = null
	_unpowered_sprite = null


## Returns true if this entity generates power (e.g. Core or Generator).
func is_source() -> bool:
	return source_strength > 0


## Returns the output power passed to neighbors based on current charge.
func get_output() -> int:
	if not conducts:
		return 0
	return maxi(charge - drop, 0)


## Returns what the output power would be from an arbitrary incoming strength.
func get_output_from(incoming: int) -> int:
	if not conducts:
		return 0
	return maxi(incoming - drop, 0)


# Callers: PowerNetwork.recompute (core/terminal/PowerNetwork.gd).
# Behavior & Mutations: Updates charge, emits charge_changed if changed, and refreshes unpowered indicator visibility.
func set_charge(v: int) -> void:
	if v == charge:
		return
	charge = v
	charge_changed.emit(charge)
	_update_unpowered_indicator()


# Callers: Wire._update_connections, EnergyComponent.can_connect_dir (core/components/energy_component.gd).
# Behavior & Mutations: Converts a cardinal Vector2i direction to its connection_mask bit; no state mutations.
static func dir_to_bit(dir: Vector2i) -> int:
	if dir == Vector2i.UP:
		return DIR_UP
	if dir == Vector2i.RIGHT:
		return DIR_RIGHT
	if dir == Vector2i.DOWN:
		return DIR_DOWN
	if dir == Vector2i.LEFT:
		return DIR_LEFT
	return 0


# Callers: PowerNetwork.get_neighbors_of (core/terminal/PowerNetwork.gd), Wire._update_connections (core/terminal/wire.gd).
# Behavior & Mutations: Returns true if this EnergyComponent permits conduction along dir; no state mutations.
func can_connect_dir(dir: Vector2i) -> bool:
	var bit := dir_to_bit(dir)
	return bit != 0 and (connection_mask & bit) != 0


# Callers: EnergyComponent._ready (core/components/energy_component.gd).
# Behavior & Mutations: Finds sibling GridBody and connects placed_in_grid / removed_from_grid listeners.
func _bind_grid_body() -> void:
	var parent := get_parent()
	if not parent:
		return
	_grid_body = parent.get_node_or_null("GridBody") as GridBody
	if not _grid_body:
		for child in parent.get_children():
			if child is GridBody:
				_grid_body = child as GridBody
				break
	if _grid_body:
		_grid_body.placed_in_grid.connect(_on_grid_placement_changed)
		_grid_body.removed_from_grid.connect(_on_grid_placement_changed)


# Callers: EnergyComponent._ready (core/components/energy_component.gd).
# Behavior & Mutations: Finds sibling DraggableBody and connects drag_started / drag_ended listeners.
func _bind_draggable_body() -> void:
	var parent := get_parent()
	if not parent:
		return
	_draggable_body = parent.get_node_or_null("DraggableBody") as DraggableBody
	if not _draggable_body:
		for child in parent.get_children():
			if child is DraggableBody:
				_draggable_body = child as DraggableBody
				break
	if _draggable_body:
		_draggable_body.drag_started.connect(_on_drag_started)
		_draggable_body.drag_ended.connect(_on_drag_ended)


# Callers: GridBody.placed_in_grid, GridBody.removed_from_grid (core/terminal/grid_body.gd).
# Behavior & Mutations: Schedules unpowered indicator refresh after deferred PowerNetwork recompute.
func _on_grid_placement_changed(_origin: Vector2i) -> void:
	_schedule_indicator_update()


# Callers: DraggableBody.drag_started (core/terminal/draggable_body.gd).
# Behavior & Mutations: Schedules indicator refresh so a dragged entity is not darkened while held.
func _on_drag_started() -> void:
	_schedule_indicator_update()


# Callers: DraggableBody.drag_ended (core/terminal/draggable_body.gd).
# Behavior & Mutations: Schedules indicator refresh so darkening re-applies once the drop settles.
func _on_drag_ended(_success: bool) -> void:
	_schedule_indicator_update()


# Callers: EnergyComponent._ready, EnergyComponent._on_grid_placement_changed, unpowered_icon setter.
# Behavior & Mutations: Queues a deferred _update_unpowered_indicator() call so PowerNetwork charge updates apply first.
func _schedule_indicator_update() -> void:
	if _indicator_update_queued or not is_inside_tree():
		return
	_indicator_update_queued = true
	call_deferred("_flush_indicator_update")


# Callers: EnergyComponent._schedule_indicator_update (deferred, core/components/energy_component.gd).
# Behavior & Mutations: Clears queue flag and refreshes indicator visibility.
func _flush_indicator_update() -> void:
	_indicator_update_queued = false
	_update_unpowered_indicator()


# Callers: EnergyComponent._ready (core/components/energy_component.gd).
# Behavior & Mutations: Creates an overlay Node2D + Sprite2D with bobbing ShaderMaterial attached to the parent Node2D.
func _setup_unpowered_indicator() -> void:
	var parent_2d := get_parent() as Node2D
	if not parent_2d:
		return

	_unpowered_root = Node2D.new()
	_unpowered_root.name = "_UnpoweredIndicator"
	_unpowered_root.z_index = 3
	_unpowered_root.position = unpowered_icon_offset
	_unpowered_root.visible = false

	_unpowered_sprite = Sprite2D.new()
	_unpowered_sprite.name = "Icon"
	_unpowered_sprite.texture = unpowered_icon
	_unpowered_sprite.scale = unpowered_icon_scale
	if unpowered_shader:
		var mat := ShaderMaterial.new()
		mat.shader = unpowered_shader
		mat.set_shader_parameter("amplitude", bob_amplitude)
		mat.set_shader_parameter("speed", bob_speed)
		_unpowered_sprite.material = mat

	_unpowered_root.add_child(_unpowered_sprite)
	# Defer add_child in case parent is still setting up children during _ready().
	parent_2d.add_child.call_deferred(_unpowered_root)


# Callers: EnergyComponent.set_charge, EnergyComponent._flush_indicator_update (core/components/energy_component.gd).
# Behavior & Mutations: Shows _unpowered_root when unpowered_icon is set, charge <= 0, not a source, and the entity is settled; darkens the parent only while placed and not being dragged.
func _update_unpowered_indicator() -> void:
	if not _unpowered_root or not is_instance_valid(_unpowered_root):
		return
	if _unpowered_sprite:
		_unpowered_sprite.texture = unpowered_icon
		_unpowered_sprite.scale = unpowered_icon_scale
	_unpowered_root.position = unpowered_icon_offset

	var is_unpowered := not is_source() and charge <= 0
	var is_placed := _grid_body == null or _grid_body.placed
	var is_dragging := _draggable_body != null and _draggable_body.is_dragging()
	var settled := is_placed and not is_dragging

	var show_icon := unpowered_icon != null and is_unpowered and not is_dragging
	if show_only_when_placed:
		show_icon = show_icon and is_placed
	_unpowered_root.visible = show_icon

	if darken_when_unpowered:
		var parent_2d := get_parent() as Node2D
		if parent_2d:
			var should_darken := is_unpowered and settled
			if should_darken:
				parent_2d.modulate = unpowered_modulate
				_unpowered_root.modulate = Color(
					1.0 / maxf(unpowered_modulate.r, 0.01),
					1.0 / maxf(unpowered_modulate.g, 0.01),
					1.0 / maxf(unpowered_modulate.b, 0.01),
					1.0 / maxf(unpowered_modulate.a, 0.01)
				)
			else:
				parent_2d.modulate = Color.WHITE
				_unpowered_root.modulate = Color.WHITE
