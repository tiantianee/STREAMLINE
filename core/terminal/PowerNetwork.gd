class_name PowerNetwork extends Node
## System orchestrator that floods electrical current through the grid and writes results into EnergyComponents.
## Does not hold electrical state itself; only reads and writes EnergyComponents across GridWorld neighbors.

signal network_recomputed()

@export var grid_world: GridWorld
@export var auto_recompute_on_grid_change: bool = true

var _dirty: bool = false


func _ready() -> void:
	add_to_group("power_network")
	_resolve_grid_world()
	request_recompute()


func _resolve_grid_world() -> void:
	if not grid_world:
		grid_world = get_tree().get_first_node_in_group("grid_world") as GridWorld

	if grid_world and auto_recompute_on_grid_change:
		if not grid_world.cell_occupied.is_connected(_on_grid_changed):
			grid_world.cell_occupied.connect(_on_grid_changed)
		if not grid_world.cell_freed.is_connected(_on_grid_changed):
			grid_world.cell_freed.connect(_on_grid_changed)


func _on_grid_changed(_cell: Vector2i, _body: GridBody) -> void:
	request_recompute()


# ---------------------------------------------------------------------------
# Recompute Queue (Debounced / Deferred)
# ---------------------------------------------------------------------------

## Requests a recalculation of the power grid, debounced to a single execution per frame.
func request_recompute() -> void:
	if _dirty:
		return
	_dirty = true
	call_deferred("_do_recompute")


func _do_recompute() -> void:
	_dirty = false
	recompute()


# ---------------------------------------------------------------------------
# Power Propagation Algorithm
# ---------------------------------------------------------------------------

## Recalculates current flow across all entities placed on the grid.
func recompute() -> void:
	if not grid_world:
		_resolve_grid_world()
	if not grid_world:
		return

	var entities := all_entities()
	var best: Dictionary = {} # GridBody -> int
	var queue: Array[GridBody] = []

	# 1. Initialize queue with all active power sources
	for body in entities:
		var energy := _find_energy_component(body)
		if energy and energy.is_source() and energy.conducts:
			best[body] = energy.source_strength
			queue.append(body)

	# 2. Flood fill through adjacent neighbors
	while not queue.is_empty():
		var cur: GridBody = queue.pop_front()
		var cur_energy := _find_energy_component(cur)
		if not cur_energy:
			continue

		var cur_power: int = best.get(cur, 0)
		var out: int = cur_energy.get_output_from(cur_power)
		if out <= 0:
			continue

		for n in get_neighbors_of(cur):
			var n_energy := _find_energy_component(n)
			if not n_energy or not n_energy.conducts:
				continue

			if out > best.get(n, 0):
				best[n] = out
				queue.append(n)

	# 3. Write final charges into each EnergyComponent (and clear unplaced ones)
	var updated_components: Array[EnergyComponent] = []
	for body in entities:
		var energy := _find_energy_component(body)
		if energy:
			energy.set_charge(best.get(body, 0))
			updated_components.append(energy)

	for node in get_tree().get_nodes_in_group("energy"):
		if node is EnergyComponent and not updated_components.has(node):
			(node as EnergyComponent).set_charge(0)

	network_recomputed.emit()


# ---------------------------------------------------------------------------
# Grid & Entity Queries
# ---------------------------------------------------------------------------

## Returns all unique GridBody entities currently placed in the GridWorld.
func all_entities() -> Array[GridBody]:
	var entities: Array[GridBody] = []
	if not grid_world:
		return entities

	for cell in grid_world._cells:
		var body: GridBody = grid_world._cells[cell]
		if body and not entities.has(body):
			entities.append(body)
	return entities


# Callers: PowerNetwork.recompute (core/terminal/PowerNetwork.gd).
# Behavior & Mutations: Returns all adjacent GridBody entities whose directional connection_masks mutually align with body; no state mutations.
func get_neighbors_of(body: GridBody) -> Array[GridBody]:
	var neighbors: Array[GridBody] = []
	if not grid_world or not body.placed:
		return neighbors

	var body_energy := _find_energy_component(body)
	var dirs := [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]
	for cell in body.get_occupied_cells():
		for dir in dirs:
			if body_energy and not body_energy.can_connect_dir(dir):
				continue
			var adj_cell = cell + dir
			var other_body := grid_world.get_body_at(adj_cell)
			if not other_body or other_body == body or neighbors.has(other_body):
				continue
			var other_energy := _find_energy_component(other_body)
			if other_energy and not other_energy.can_connect_dir(-dir):
				continue
			neighbors.append(other_body)
	return neighbors


## Locates the EnergyComponent associated with a given GridBody.
func _find_energy_component(body: GridBody) -> EnergyComponent:
	if not body:
		return null
	var parent := body.get_parent()
	if parent:
		var ec := parent.get_node_or_null("EnergyComponent") as EnergyComponent
		if ec:
			return ec
		for child in parent.get_children():
			if child is EnergyComponent:
				return child
	var direct := body.get_node_or_null("EnergyComponent") as EnergyComponent
	if direct:
		return direct
	return null
