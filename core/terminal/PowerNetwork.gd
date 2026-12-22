class_name PowerNetwork
extends Node
## Solves the power graph as a general resistive circuit.
## Wires are ideal (same electrical node), terminals decide per placement whether
## their mounted loads are taps (parallel) or in-line bridges (series), and each
## island is solved with nodal analysis (Gauss-Seidel) so mixed circuits work.

signal network_recomputed

## Terminal modes resolved every solve.
const MODE_TAP: int = 0
const MODE_END: int = 1
const MODE_IN_LINE: int = 2

## Ideal sources are fixed nodes; no internal resistance is needed.
const SOLVER_MAX_ITERATIONS: int = 250
const SOLVER_TOLERANCE: float = 1e-6

## Groups the power components owned by one GridBody entity.
class PowerRecord:
	var body: GridBody
	var supply: PowerSupplyComponent
	var users: Array[PowerUserComponent] = []
	var passing: PowerPassingComponent
	var mode: int = 0
	var inline_a: Array = []
	var inline_b: Array = []

@export var grid_world: GridWorld
@export var auto_recompute_on_grid_change: bool = true

const DIRS: Array[Vector2i] = [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]

var _dirty: bool = false
## Union-find parent map (body instance id -> parent id) rebuilt per island.
var _uf_parent: Dictionary = {}


# Callers: Godot Engine (on node ready).
# Behavior & Mutations: Registers in "power_network", resolves GridWorld, connects grid signals, requests the first solve.
func _ready() -> void:
	add_to_group("power_network")
	_resolve_grid_world()
	if grid_world and auto_recompute_on_grid_change:
		if not grid_world.cell_occupied.is_connected(_on_grid_changed):
			grid_world.cell_occupied.connect(_on_grid_changed)
		if not grid_world.cell_freed.is_connected(_on_grid_changed):
			grid_world.cell_freed.connect(_on_grid_changed)
	request_recompute()


# Callers: Godot Engine (when node exits scene tree, e.g. on restart).
# Behavior & Mutations: Disconnects grid signals and clears the pending solve flag.
func _exit_tree() -> void:
	_dirty = false
	if grid_world and is_instance_valid(grid_world):
		if grid_world.cell_occupied.is_connected(_on_grid_changed):
			grid_world.cell_occupied.disconnect(_on_grid_changed)
		if grid_world.cell_freed.is_connected(_on_grid_changed):
			grid_world.cell_freed.disconnect(_on_grid_changed)


# Callers: PowerNetwork._ready, PowerNetwork.recompute (core/terminal/PowerNetwork.gd).
# Behavior & Mutations: Resolves GridWorld from the "grid_world" group when unassigned.
func _resolve_grid_world() -> void:
	if not grid_world and is_inside_tree():
		grid_world = get_tree().get_first_node_in_group("grid_world") as GridWorld


# Callers: GridWorld.cell_occupied / cell_freed (core/terminal/grid_world.gd).
# Behavior & Mutations: Marks the network dirty; no immediate solve.
func _on_grid_changed(_cell: Vector2i, _body: GridBody) -> void:
	request_recompute()


# ---------------------------------------------------------------------------
# Recompute Queue (Debounced / Deferred)
# ---------------------------------------------------------------------------

# Callers: grid signals, Wire, Lever, Terminal, PowerNetwork._ready.
# Behavior & Mutations: Queues one deferred solve per frame; sets _dirty.
func request_recompute() -> void:
	if _dirty or not is_inside_tree():
		return
	_dirty = true
	call_deferred("_do_recompute")


# Callers: PowerNetwork.request_recompute (deferred, core/terminal/PowerNetwork.gd).
# Behavior & Mutations: Clears _dirty and runs recompute() when still inside the tree.
func _do_recompute() -> void:
	_dirty = false
	if not is_inside_tree():
		return
	recompute()


# ---------------------------------------------------------------------------
# Circuit Solver
# ---------------------------------------------------------------------------

# Callers: PowerNetwork._do_recompute (core/terminal/PowerNetwork.gd).
# Behavior & Mutations: Collects records, builds adjacency/reachability, solves each island, zeroes detached components, emits network_recomputed.
func recompute() -> void:
	if not is_inside_tree():
		return
	if not grid_world:
		_resolve_grid_world()
	if not grid_world:
		return

	var records := _collect_records()
	var adjacency := _build_adjacency(records)
	var islands := _find_islands(records, adjacency)
	var reachable := _find_reachable(records, adjacency)
	for island: Array in islands:
		_solve_island(island, records, adjacency, reachable)
	_zero_detached(records)
	network_recomputed.emit()


# Callers: PowerNetwork.recompute (core/terminal/PowerNetwork.gd).
# Behavior & Mutations: Groups placed supply/user/passing components by owning GridBody, then appends loads mounted inside terminals; returns id -> PowerRecord.
func _collect_records() -> Dictionary:
	var records: Dictionary = {}
	for node in get_tree().get_nodes_in_group("power_supply"):
		_add_to_records(records, node, "supply")
	for node in get_tree().get_nodes_in_group("power_user"):
		_add_to_records(records, node, "user")
	for node in get_tree().get_nodes_in_group("power_passing"):
		_add_to_records(records, node, "passing")
	_append_mounted_users(records)
	return records


# Callers: PowerNetwork._collect_records (core/terminal/PowerNetwork.gd).
# Behavior & Mutations: Asks each terminal-like entity for the loads mounted in it and adds them to its record.
func _append_mounted_users(records: Dictionary) -> void:
	for id in records:
		var record = records[id]
		var entity: Node = record.body.get_parent()
		if entity == null or not entity.has_method("get_mounted_power_users"):
			continue
		for user in entity.call("get_mounted_power_users"):
			if user is PowerUserComponent and not record.users.has(user):
				record.users.append(user)


# Callers: PowerNetwork._collect_records (core/terminal/PowerNetwork.gd).
# Behavior & Mutations: Adds one component to its body's record when the body is placed in this GridWorld.
func _add_to_records(records: Dictionary, node: Node, kind: String) -> void:
	var component := node as PowerComponent
	if component == null:
		return
	var body := component.get_grid_body()
	if body == null or not body.placed or body.grid_world != grid_world:
		return
	var id := body.get_instance_id()
	var record = records.get(id)
	if record == null:
		record = PowerRecord.new()
		record.body = body
		records[id] = record
	match kind:
		"supply":
			record.supply = node as PowerSupplyComponent
		"user":
			var user := node as PowerUserComponent
			if not record.users.has(user):
				record.users.append(user)
		"passing":
			record.passing = node as PowerPassingComponent


# Callers: PowerNetwork.recompute (core/terminal/PowerNetwork.gd).
# Behavior & Mutations: Builds undirected (island) and directed (reachability) adjacency from GridWorld cells.
func _build_adjacency(records: Dictionary) -> Dictionary:
	var adjacency: Dictionary = {}
	for id in records:
		adjacency[id] = {"undirected": [], "directed": []}

	for id in records:
		var record = records[id]
		for cell: Vector2i in record.body.get_occupied_cells():
			for dir: Vector2i in DIRS:
				var other := grid_world.get_body_at(cell + dir)
				if other == null or other == record.body:
					continue
				var other_id := other.get_instance_id()
				if not records.has(other_id):
					continue
				var other_record = records[other_id]
				var forward: bool = _can_emit(record, dir) and _can_receive(other_record, -dir)
				var backward: bool = _can_emit(other_record, -dir) and _can_receive(record, dir)
				if not forward and not backward:
					continue
				_add_unique(adjacency[id]["undirected"], other_id)
				_add_unique(adjacency[other_id]["undirected"], id)
				if forward:
					_add_unique(adjacency[id]["directed"], other_id)
				if backward:
					_add_unique(adjacency[other_id]["directed"], id)
	return adjacency


# Callers: PowerNetwork._build_adjacency (core/terminal/PowerNetwork.gd).
# Behavior & Mutations: Returns true when the record may send power toward dir; no mutations.
func _can_emit(record, dir: Vector2i) -> bool:
	if record.passing:
		return record.passing.can_output_to(dir)
	return record.supply != null


# Callers: PowerNetwork._build_adjacency (core/terminal/PowerNetwork.gd).
# Behavior & Mutations: Returns true when the record may accept power arriving from dir_toward_emitter; no mutations.
func _can_receive(record, dir_toward_emitter: Vector2i) -> bool:
	if record.passing:
		return record.passing.is_open and record.passing.can_connect_dir(dir_toward_emitter)
	return true


# Callers: PowerNetwork.recompute (core/terminal/PowerNetwork.gd).
# Behavior & Mutations: Splits records into undirected connected components; returns an Array of id Arrays.
func _find_islands(records: Dictionary, adjacency: Dictionary) -> Array:
	var islands: Array = []
	var visited: Dictionary = {}
	for id in records:
		if visited.has(id):
			continue
		var island: Array = []
		var queue: Array = [id]
		visited[id] = true
		while not queue.is_empty():
			var current: int = queue.pop_back()
			island.append(current)
			for neighbor: int in adjacency[current]["undirected"]:
				if not visited.has(neighbor):
					visited[neighbor] = true
					queue.append(neighbor)
		islands.append(island)
	return islands


# Callers: PowerNetwork.recompute (core/terminal/PowerNetwork.gd).
# Behavior & Mutations: Directed flood from every supply; returns reachable body ids.
func _find_reachable(records: Dictionary, adjacency: Dictionary) -> Dictionary:
	var reached: Dictionary = {}
	var queue: Array = []
	for id in records:
		if records[id].supply:
			reached[id] = true
			queue.append(id)
	while not queue.is_empty():
		var current: int = queue.pop_back()
		for neighbor: int in adjacency[current]["directed"]:
			if not reached.has(neighbor):
				reached[neighbor] = true
				queue.append(neighbor)
	return reached


# ---------------------------------------------------------------------------
# Island Solve
# ---------------------------------------------------------------------------

# Callers: PowerNetwork.recompute (core/terminal/PowerNetwork.gd).
# Behavior & Mutations: Resolves terminal modes, merges ideal-wire nodes, solves the resistive network, writes V/I/P back.
func _solve_island(island: Array, records: Dictionary, adjacency: Dictionary, reachable: Dictionary) -> void:
	var supplies: Array[PowerSupplyComponent] = []
	for id: int in island:
		if records[id].supply:
			supplies.append(records[id].supply)

	if supplies.is_empty():
		_clear_island(island, records)
		return

	for supply in supplies:
		for other in supplies:
			if supply != other and not is_equal_approx(supply.voltage, other.voltage):
				push_warning("PowerNetwork: supplies with different voltages; the circuit will resolve them through their internal resistance.")

	_resolve_terminal_modes(island, records, adjacency)

	# Merge cells/entities joined by closed passing components (terminals in
	# IN_LINE mode keep their two sides separate; their load bridges them).
	_uf_reset(island)
	for id: int in island:
		for other_id: int in adjacency[id]["undirected"]:
			if records[id].mode == MODE_IN_LINE or records[other_id].mode == MODE_IN_LINE:
				continue
			_uf_union(id, other_id)
	for id: int in island:
		var record = records[id]
		if record.mode == MODE_IN_LINE and not record.inline_a.is_empty():
			_uf_union(id, record.inline_a[0])

	# Node indices: 0 = ground, 1..N = union-find roots.
	var root_to_index: Dictionary = {}
	var next_index: int = 1
	for id: int in island:
		var root := _uf_find(id)
		if not root_to_index.has(root):
			root_to_index[root] = next_index
			next_index += 1

	var conductance: Dictionary = {}
	var supply_nodes: Dictionary = {}

	for id: int in island:
		var record = records[id]
		if record.supply:
			var node: int = _node_index(id, root_to_index)
			if not supply_nodes.has(node):
				supply_nodes[node] = []
			supply_nodes[node].append(record.supply)
		for user: PowerUserComponent in record.users:
			var a: int = _node_index(id, root_to_index)
			var b: int = 0
			if record.mode == MODE_IN_LINE and not record.inline_a.is_empty() and not record.inline_b.is_empty():
				a = _node_index(record.inline_a[0], root_to_index)
				b = _node_index(record.inline_b[0], root_to_index)
			_add_conductance(conductance, a, b, 1.0 / maxf(user.resistance, PowerUserComponent.MIN_RESISTANCE))

	var voltages := _solve_conductances(conductance, supply_nodes)

	for id: int in island:
		var record = records[id]
		if record.passing:
			if record.mode == MODE_IN_LINE and not record.inline_a.is_empty() and not record.inline_b.is_empty():
				var va := _voltage_of(record.inline_a[0], voltages, root_to_index)
				var vb := _voltage_of(record.inline_b[0], voltages, root_to_index)
				record.passing.set_node_voltage(maxf(va, vb))
			else:
				record.passing.set_node_voltage(_voltage_of(id, voltages, root_to_index))

		for user: PowerUserComponent in record.users:
			var a: int = _node_index(id, root_to_index)
			var b: int = 0
			if record.mode == MODE_IN_LINE and not record.inline_a.is_empty() and not record.inline_b.is_empty():
				a = _node_index(record.inline_a[0], root_to_index)
				b = _node_index(record.inline_b[0], root_to_index)
			var applied := absf(_voltage_at(a, voltages) - _voltage_at(b, voltages))
			if record.mode != MODE_IN_LINE and not reachable.has(id):
				applied = 0.0
			user.apply_voltage(applied)

		var entity: Node = record.body.get_parent()
		if entity and entity.has_method("refresh_socket_power"):
			entity.call("refresh_socket_power")

	# Ideal source current is the net current leaving its node (KCL).
	for node: int in supply_nodes:
		var supplies_at_node: Array = supply_nodes[node]
		var v_node := _voltage_at(node, voltages)
		var total := 0.0
		var node_edges: Dictionary = conductance.get(node, {})
		for other in node_edges:
			total += float(node_edges[other]) * (v_node - _voltage_at(other, voltages))
		total = maxf(total, 0.0) / float(supplies_at_node.size())
		for supply: PowerSupplyComponent in supplies_at_node:
			supply.set_delivered_current(total)


# Callers: PowerNetwork._solve_island (core/terminal/PowerNetwork.gd).
# Behavior & Mutations: Decides TAP / END / IN_LINE per terminal from its neighbor sides and bridge status.
func _resolve_terminal_modes(island: Array, records: Dictionary, adjacency: Dictionary) -> void:
	for id: int in island:
		var record = records[id]
		record.mode = MODE_TAP
		record.inline_a = []
		record.inline_b = []
		if record.passing == null or record.users.is_empty():
			continue
		var entity: Node = record.body.get_parent()
		if entity == null or not entity.has_method("get_mounted_power_users"):
			continue

		var dir_to_neighbor: Dictionary = {}
		for other_id: int in adjacency[id]["undirected"]:
			for bit: int in _directions_between(record.body, records[other_id].body):
				if not dir_to_neighbor.has(bit):
					dir_to_neighbor[bit] = other_id

		var bits: Array = dir_to_neighbor.keys()
		if bits.size() == 1:
			record.mode = MODE_END
		elif bits.size() == 2 and _are_opposite(bits[0], bits[1]):
			var a_id: int = dir_to_neighbor[bits[0]]
			var b_id: int = dir_to_neighbor[bits[1]]
			# Only a true bridge is series; a loop around the terminal keeps it a tap.
			if not _connected_without(adjacency, a_id, b_id, id):
				record.mode = MODE_IN_LINE
				record.inline_a = _collect_group(adjacency, a_id, id)
				record.inline_b = _collect_group(adjacency, b_id, id)


# Callers: PowerNetwork._solve_island (core/terminal/PowerNetwork.gd).
# Behavior & Mutations: Zeroes every load/line in an island without a supply and refreshes terminals.
func _clear_island(island: Array, records: Dictionary) -> void:
	for id: int in island:
		var record = records[id]
		if record.passing:
			record.passing.set_node_voltage(0.0)
		for user: PowerUserComponent in record.users:
			user.apply_voltage(0.0)
		var entity: Node = record.body.get_parent()
		if entity and entity.has_method("refresh_socket_power"):
			entity.call("refresh_socket_power")
		if record.supply:
			record.supply.set_delivered_current(0.0)


# ---------------------------------------------------------------------------
# Nodal Analysis (Gauss-Seidel)
# ---------------------------------------------------------------------------

# Callers: PowerNetwork._solve_island (core/terminal/PowerNetwork.gd).
# Behavior & Mutations: Iterates node voltages until KCL converges (supply nodes fixed); returns node index -> voltage.
func _solve_conductances(graph: Dictionary, fixed_nodes: Dictionary) -> Dictionary:
	var voltages: Dictionary = {}
	for node: int in graph:
		voltages[node] = 0.0
	voltages[0] = 0.0
	for node: int in fixed_nodes:
		var supplies_at_node: Array = fixed_nodes[node]
		var v: float = supplies_at_node[0].voltage
		for supply: PowerSupplyComponent in supplies_at_node:
			v = maxf(v, supply.voltage)
		voltages[node] = v

	for _iteration in SOLVER_MAX_ITERATIONS:
		var max_delta := 0.0
		for node: int in graph:
			if node == 0 or fixed_nodes.has(node):
				continue
			var neighbors: Dictionary = graph[node]
			var diagonal := 0.0
			var weighted := 0.0
			for other in neighbors:
				var g: float = neighbors[other]
				diagonal += g
				weighted += g * _voltage_at(other, voltages)
			if diagonal <= 0.0:
				continue
			var target: float = weighted / diagonal
			var delta := absf(target - float(voltages.get(node, 0.0)))
			max_delta = maxf(max_delta, delta)
			voltages[node] = target
		if max_delta < SOLVER_TOLERANCE:
			break
	return voltages


# Callers: PowerNetwork._solve_island (core/terminal/PowerNetwork.gd).
# Behavior & Mutations: Adds conductance g between node a and node b (0 = ground) in both directions.
func _add_conductance(graph: Dictionary, a: int, b: int, g: float) -> void:
	if a == b or g <= 0.0:
		return
	if a != 0:
		if not graph.has(a):
			graph[a] = {}
		graph[a][b] = graph[a].get(b, 0.0) + g
	if b != 0:
		if not graph.has(b):
			graph[b] = {}
		graph[b][a] = graph[b].get(a, 0.0) + g


# ---------------------------------------------------------------------------
# Union-Find
# ---------------------------------------------------------------------------

func _uf_reset(ids: Array) -> void:
	_uf_parent.clear()
	for id: int in ids:
		_uf_parent[id] = id


func _uf_find(id: int) -> int:
	var root: int = id
	while _uf_parent.get(root, root) != root:
		root = _uf_parent[root]
	while _uf_parent.get(id, id) != root:
		var next: int = _uf_parent[id]
		_uf_parent[id] = root
		id = next
	return root


func _uf_union(a: int, b: int) -> void:
	var ra := _uf_find(a)
	var rb := _uf_find(b)
	if ra != rb:
		_uf_parent[rb] = ra


# ---------------------------------------------------------------------------
# Topology Helpers
# ---------------------------------------------------------------------------

# Callers: PowerNetwork._resolve_terminal_modes (core/terminal/PowerNetwork.gd).
# Behavior & Mutations: Returns the port bits through which a and b touch; no mutations.
func _directions_between(a: GridBody, b: GridBody) -> Array[int]:
	var dirs: Array[int] = []
	for cell: Vector2i in a.get_occupied_cells():
		for dir: Vector2i in DIRS:
			if grid_world.get_body_at(cell + dir) != b:
				continue
			var bit := PowerPassingComponent.dir_to_bit(dir)
			if bit != 0 and not dirs.has(bit):
				dirs.append(bit)
	return dirs


# Callers: PowerNetwork._resolve_terminal_modes (core/terminal/PowerNetwork.gd).
# Behavior & Mutations: Returns true when two port bits face each other; no mutations.
func _are_opposite(a: int, b: int) -> bool:
	return (a == PowerPassingComponent.DIR_UP and b == PowerPassingComponent.DIR_DOWN) \
		or (a == PowerPassingComponent.DIR_DOWN and b == PowerPassingComponent.DIR_UP) \
		or (a == PowerPassingComponent.DIR_LEFT and b == PowerPassingComponent.DIR_RIGHT) \
		or (a == PowerPassingComponent.DIR_RIGHT and b == PowerPassingComponent.DIR_LEFT)


# Callers: PowerNetwork._resolve_terminal_modes (core/terminal/PowerNetwork.gd).
# Behavior & Mutations: BFS from start ignoring excluded; returns whether target is reached.
func _connected_without(adjacency: Dictionary, start: int, target: int, excluded: int) -> bool:
	if start == target:
		return true
	var visited: Dictionary = {excluded: true, start: true}
	var queue: Array = [start]
	while not queue.is_empty():
		var current: int = queue.pop_back()
		for neighbor: int in adjacency[current]["undirected"]:
			if neighbor == target:
				return true
			if not visited.has(neighbor):
				visited[neighbor] = true
				queue.append(neighbor)
	return false


# Callers: PowerNetwork._resolve_terminal_modes (core/terminal/PowerNetwork.gd).
# Behavior & Mutations: BFS collecting one side of a bridge, ignoring excluded; returns body ids.
func _collect_group(adjacency: Dictionary, start: int, excluded: int) -> Array:
	var group: Array = []
	var visited: Dictionary = {excluded: true}
	var queue: Array = [start]
	while not queue.is_empty():
		var current: int = queue.pop_back()
		if visited.has(current):
			continue
		visited[current] = true
		group.append(current)
		for neighbor: int in adjacency[current]["undirected"]:
			if not visited.has(neighbor):
				queue.append(neighbor)
	return group


# ---------------------------------------------------------------------------
# Node Index Helpers
# ---------------------------------------------------------------------------

func _node_index(id: int, root_to_index: Dictionary) -> int:
	return root_to_index.get(_uf_find(id), 0)


func _voltage_of(id: int, voltages: Dictionary, root_to_index: Dictionary) -> float:
	return _voltage_at(_node_index(id, root_to_index), voltages)


func _voltage_at(index: int, voltages: Dictionary) -> float:
	if index == 0:
		return 0.0
	return float(voltages.get(index, 0.0))


# Callers: PowerNetwork._build_adjacency (core/terminal/PowerNetwork.gd).
# Behavior & Mutations: Appends value when absent; no other mutations.
func _add_unique(array: Array, value: int) -> void:
	if not array.has(value):
		array.append(value)


# Callers: PowerNetwork.recompute (core/terminal/PowerNetwork.gd).
# Behavior & Mutations: Zeroes components whose body is not part of this solve (unplaced, detached, other scene) and unregistered plugin loads.
func _zero_detached(records: Dictionary) -> void:
	var included_users: Dictionary = {}
	for id in records:
		for user: PowerUserComponent in records[id].users:
			included_users[user.get_instance_id()] = true

	for node in get_tree().get_nodes_in_group("power_user"):
		var user := node as PowerUserComponent
		if user and not included_users.has(user.get_instance_id()):
			user.apply_voltage(0.0)
	for node in get_tree().get_nodes_in_group("power_passing"):
		var passing := node as PowerPassingComponent
		if passing and not _is_in_records(records, passing):
			passing.set_node_voltage(0.0)
	for node in get_tree().get_nodes_in_group("power_supply"):
		var supply := node as PowerSupplyComponent
		if supply and not _is_in_records(records, supply):
			supply.set_delivered_current(0.0)


# Callers: PowerNetwork._zero_detached (core/terminal/PowerNetwork.gd).
# Behavior & Mutations: Returns true when the component's body was part of this solve; no mutations.
func _is_in_records(records: Dictionary, component: PowerComponent) -> bool:
	var body := component.get_grid_body()
	return body != null and records.has(body.get_instance_id())
