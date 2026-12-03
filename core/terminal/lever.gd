class_name Lever extends Node2D
## Toggleable conductor node on GridWorld. Click to open/close conduction in PowerNetwork.

@onready var visual: NinePatchRect = get_node_or_null("Visual") as NinePatchRect
@onready var grid_body: GridBody = get_node_or_null("GridBody") as GridBody
@onready var draggable_body: DraggableBody = get_node_or_null("DraggableBody") as DraggableBody
@onready var energy: EnergyComponent = get_node_or_null("EnergyComponent") as EnergyComponent
@onready var tooltip: TooltipComponent = get_node_or_null("TooltipComponent") as TooltipComponent


# Callers: Godot Engine (on node ready).
# Behavior & Mutations: Connects EnergyComponent.charge_changed and updates initial visual tint.
func _ready() -> void:
	if energy:
		energy.charge_changed.connect(_on_charge_changed)
	_update_visual()


# Callers: InteractComponent._trigger_interaction (core/components/interact_component.gd).
# Behavior & Mutations: Toggles energy.conducts, updates visual state, and requests PowerNetwork recompute.
func start_interaction() -> void:
	if not energy:
		return
	energy.conducts = not energy.conducts
	_update_visual()
	if is_inside_tree():
		var pn := get_tree().get_first_node_in_group("power_network") as PowerNetwork
		if pn:
			pn.request_recompute()


# Callers: EnergyComponent.charge_changed (core/components/energy_component.gd).
# Behavior & Mutations: Refreshes visual tint when received electrical charge changes.
func _on_charge_changed(_new_charge: int) -> void:
	_update_visual()


# Callers: Lever._ready, Lever.start_interaction, Lever._on_charge_changed (core/terminal/lever.gd).
# Behavior & Mutations: Tints visual to reflect closed/powered, closed/unpowered, or open state.
func _update_visual() -> void:
	if not visual or not energy:
		return
	if not energy.conducts:
		visual.modulate = Color(0.85, 0.3, 0.3, 1.0)
	elif energy.charge > 0:
		visual.modulate = Color(0.35, 1.0, 0.5, 1.0)
	else:
		visual.modulate = Color(0.75, 0.85, 0.75, 1.0)
