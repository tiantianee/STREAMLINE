class_name Lever extends Node2D
## Toggleable conductor node on GridWorld. Click to open/close conduction in PowerNetwork.
## Plays a transition animation before switching between "on" and "off" animations in both directions,
## and auto-faces Horizontal (0 deg, Left/Right) or Vertical (90 deg, Up/Down) toward available intake tiles.

@export var anim_on: StringName = &"on"
@export var anim_off: StringName = &"off"
@export var anim_transition: StringName = &"transition"

@onready var anim_sprite: AnimatedSprite2D = get_node_or_null("AnimatedSprite2D") as AnimatedSprite2D
@onready var grid_body: GridBody = get_node_or_null("GridBody") as GridBody
@onready var draggable_body: DraggableBody = get_node_or_null("DraggableBody") as DraggableBody
@onready var energy: EnergyComponent = get_node_or_null("EnergyComponent") as EnergyComponent
@onready var tooltip: TooltipComponent = get_node_or_null("TooltipComponent") as TooltipComponent

var _grid_world: GridWorld = null
var _power_network: PowerNetwork = null


# Callers: Godot Engine (on node ready).
# Behavior & Mutations: Connects EnergyComponent, GridBody, GridWorld, PowerNetwork, and AnimatedSprite2D signals and sets initial facing/animation.
func _ready() -> void:
	if energy:
		energy.connection_mask = EnergyComponent.DIR_LEFT | EnergyComponent.DIR_RIGHT
		energy.charge_changed.connect(_on_charge_changed)
	if anim_sprite:
		anim_sprite.animation_finished.connect(_on_animation_finished)
	if grid_body:
		grid_body.placed_in_grid.connect(_on_body_grid_event)
		grid_body.moved_in_grid.connect(_on_body_moved)
		grid_body.removed_from_grid.connect(_on_body_grid_event)

	_resolve_world_refs()
	_update_facing(false)
	_apply_phase_animation()
	_update_charge_visual()


# Callers: Godot Engine (when node exits scene tree).
# Behavior & Mutations: Disconnects GridWorld and PowerNetwork signals.
func _exit_tree() -> void:
	_disconnect_world_refs()


# Callers: InteractComponent._trigger_interaction (core/components/interact_component.gd).
# Behavior & Mutations: Toggles energy.conducts, plays transition animation before target phase, and requests PowerNetwork recompute.
func start_interaction() -> void:
	if not energy:
		return
	energy.conducts = not energy.conducts
	_play_phase_transition()
	if _power_network and is_instance_valid(_power_network):
		_power_network.request_recompute()
	elif is_inside_tree():
		var pn := get_tree().get_first_node_in_group("power_network") as PowerNetwork
		if pn:
			pn.request_recompute()


# Callers: EnergyComponent.charge_changed (core/components/energy_component.gd).
# Behavior & Mutations: Updates powered/unpowered modulate on anim_sprite when received charge changes.
func _on_charge_changed(_new_charge: int) -> void:
	_update_charge_visual()


# Callers: AnimatedSprite2D.animation_finished (scenes/player/lever.tscn).
# Behavior & Mutations: Switches from transition animation to "on" or "off" based on energy.conducts.
func _on_animation_finished() -> void:
	if not anim_sprite:
		return
	if anim_sprite.animation == anim_transition:
		_apply_phase_animation()


# Callers: GridBody.placed_in_grid, GridBody.removed_from_grid (core/terminal/grid_body.gd).
# Behavior & Mutations: Re-resolves world refs and updates auto-facing rotation and connection_mask.
func _on_body_grid_event(_origin: Vector2i) -> void:
	_resolve_world_refs()
	_update_facing(true)


# Callers: GridBody.moved_in_grid (core/terminal/grid_body.gd).
# Behavior & Mutations: Re-resolves world refs and updates auto-facing rotation and connection_mask.
func _on_body_moved(_from_origin: Vector2i, _to_origin: Vector2i) -> void:
	_resolve_world_refs()
	_update_facing(true)


# Callers: GridWorld.cell_occupied, GridWorld.cell_freed (core/terminal/grid_world.gd).
# Behavior & Mutations: Updates lever facing when an adjacent cell changes.
func _on_grid_changed(cell: Vector2i, _body: GridBody) -> void:
	if not grid_body or not grid_body.placed:
		return
	var diff := (cell - grid_body.grid_origin).abs()
	if diff.x + diff.y <= 1:
		_update_facing(true)


# Callers: PowerNetwork.network_recomputed (core/terminal/PowerNetwork.gd).
# Behavior & Mutations: Re-evaluates intake power priority in case an upstream source turned on/off.
func _on_network_recomputed() -> void:
	if grid_body and grid_body.placed:
		_update_facing(true)


# Callers: Lever._ready, Lever._on_body_grid_event, Lever._on_body_moved (core/terminal/lever.gd).
# Behavior & Mutations: Finds GridWorld and PowerNetwork and connects listeners.
func _resolve_world_refs() -> void:
	var target_world: GridWorld = grid_body.grid_world if grid_body and grid_body.grid_world else null
	if not target_world and is_inside_tree():
		target_world = get_tree().get_first_node_in_group("grid_world") as GridWorld

	if target_world != _grid_world:
		if _grid_world and is_instance_valid(_grid_world):
			if _grid_world.cell_occupied.is_connected(_on_grid_changed):
				_grid_world.cell_occupied.disconnect(_on_grid_changed)
			if _grid_world.cell_freed.is_connected(_on_grid_changed):
				_grid_world.cell_freed.disconnect(_on_grid_changed)
		_grid_world = target_world
		if _grid_world:
			_grid_world.cell_occupied.connect(_on_grid_changed)
			_grid_world.cell_freed.connect(_on_grid_changed)

	var target_pn: PowerNetwork = get_tree().get_first_node_in_group("power_network") as PowerNetwork if is_inside_tree() else null
	if target_pn != _power_network:
		if _power_network and is_instance_valid(_power_network):
			if _power_network.network_recomputed.is_connected(_on_network_recomputed):
				_power_network.network_recomputed.disconnect(_on_network_recomputed)
		_power_network = target_pn
		if _power_network:
			_power_network.network_recomputed.connect(_on_network_recomputed)


# Callers: Lever._exit_tree (core/terminal/lever.gd).
# Behavior & Mutations: Disconnects GridWorld and PowerNetwork listeners.
func _disconnect_world_refs() -> void:
	if _grid_world and is_instance_valid(_grid_world):
		if _grid_world.cell_occupied.is_connected(_on_grid_changed):
			_grid_world.cell_occupied.disconnect(_on_grid_changed)
		if _grid_world.cell_freed.is_connected(_on_grid_changed):
			_grid_world.cell_freed.disconnect(_on_grid_changed)
	_grid_world = null

	if _power_network and is_instance_valid(_power_network):
		if _power_network.network_recomputed.is_connected(_on_network_recomputed):
			_power_network.network_recomputed.disconnect(_on_network_recomputed)
	_power_network = null


# Callers: Lever._ready, Lever._on_body_grid_event, Lever._on_body_moved, Lever._on_grid_changed, Lever._on_network_recomputed.
# Behavior & Mutations: Rotates anim_sprite (0 deg horizontal or 90 deg vertical) toward available intake/neighbor tiles, updates energy.connection_mask, and requests PowerNetwork recompute if mask changed.
func _update_facing(request_recompute_on_change: bool) -> void:
	var vertical := false

	if grid_body and grid_body.placed and _grid_world:
		var horiz_has_neighbor := false
		var horiz_has_wire := false
		var horiz_has_power := false
		var vert_has_neighbor := false
		var vert_has_wire := false
		var vert_has_power := false

		for dir: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			var other_body := _grid_world.get_body_at(grid_body.grid_origin + dir)
			if not other_body or other_body == grid_body:
				continue
			var other_energy := _find_energy_on(other_body)
			if not other_energy:
				continue
			var is_wire := other_body.get_parent() is Wire
			if not is_wire and not other_energy.can_connect_dir(-dir):
				continue

			var provides_power := other_energy.is_source() or other_energy.get_output() > 0 or other_energy.charge > 0
			if dir == Vector2i.LEFT or dir == Vector2i.RIGHT:
				horiz_has_neighbor = true
				if is_wire:
					horiz_has_wire = true
				if provides_power:
					horiz_has_power = true
			else:
				vert_has_neighbor = true
				if is_wire:
					vert_has_wire = true
				if provides_power:
					vert_has_power = true

		if vert_has_power and not horiz_has_power:
			vertical = true
		elif horiz_has_power and not vert_has_power:
			vertical = false
		elif vert_has_wire and not horiz_has_wire:
			vertical = true
		elif horiz_has_wire and not vert_has_wire:
			vertical = false
		elif vert_has_neighbor and not horiz_has_neighbor:
			vertical = true
		else:
			vertical = false

	var new_mask := (EnergyComponent.DIR_UP | EnergyComponent.DIR_DOWN) if vertical else (EnergyComponent.DIR_LEFT | EnergyComponent.DIR_RIGHT)
	var mask_changed := energy != null and energy.connection_mask != new_mask

	if energy:
		energy.connection_mask = new_mask
	if anim_sprite:
		anim_sprite.rotation = PI * 0.5 if vertical else 0.0

	if mask_changed and grid_body and grid_body.placed:
		SignalBus.grid_connection_changed.emit(grid_body.grid_origin)

	if request_recompute_on_change and mask_changed and _power_network and is_instance_valid(_power_network):
		_power_network.request_recompute()


# Callers: Lever._update_facing (core/terminal/lever.gd).
# Behavior & Mutations: Resolves EnergyComponent attached to body's parent entity; no state mutations.
func _find_energy_on(body: GridBody) -> EnergyComponent:
	var parent := body.get_parent()
	if not parent:
		return null
	var ec := parent.get_node_or_null("EnergyComponent") as EnergyComponent
	if ec:
		return ec
	for child in parent.get_children():
		if child is EnergyComponent:
			return child as EnergyComponent
	return null


# Callers: Lever.start_interaction (core/terminal/lever.gd).
# Behavior & Mutations: Plays anim_transition first when changing phase, or applies target phase immediately if missing.
func _play_phase_transition() -> void:
	if not anim_sprite or not anim_sprite.sprite_frames:
		return
	if anim_sprite.sprite_frames.has_animation(anim_transition):
		anim_sprite.stop()
		anim_sprite.frame = 0
		anim_sprite.play(anim_transition)
	else:
		_apply_phase_animation()


# Callers: Lever._ready, Lever._on_animation_finished, Lever._play_phase_transition (core/terminal/lever.gd).
# Behavior & Mutations: Plays anim_on if energy.conducts is true, otherwise anim_off.
func _apply_phase_animation() -> void:
	if not anim_sprite or not energy or not anim_sprite.sprite_frames:
		return
	var target_anim := anim_on if energy.conducts else anim_off
	if anim_sprite.sprite_frames.has_animation(target_anim):
		anim_sprite.play(target_anim)


# Callers: Lever._ready, Lever._on_charge_changed (core/terminal/lever.gd).
# Behavior & Mutations: Modulates anim_sprite to indicate powered vs unpowered state.
func _update_charge_visual() -> void:
	if not anim_sprite or not energy:
		return
	anim_sprite.modulate = Color.WHITE if energy.charge > 0 else Color(0.55, 0.55, 0.6, 1.0)
