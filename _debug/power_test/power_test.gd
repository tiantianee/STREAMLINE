extends Node2D
## Headless integration test for the textbook-parallel power solver.
## Builds a GridWorld + PowerNetwork at runtime, then asserts solver and
## Terminal -> Socket -> Turret behaviour. Exits non-zero on failure.

const TERMINAL_SCENE := preload("res://scenes/player/terminal.tscn")
const TURRET_SCENE := preload("res://scenes/plugins_turrets/basic_turret.tscn")
const TERMINAL_DATA := preload("res://data/terminals/terminal_1x1.tres")

var grid_world: GridWorld
var power_network: PowerNetwork
var _failures: int = 0


# Callers: Godot Engine (scene start).
# Behavior & Mutations: Builds the grid/network, runs every scenario, then quits with the failure count.
func _ready() -> void:
	grid_world = GridWorld.new()
	grid_world.center_on_viewport = false
	grid_world.debug_draw_grid = false
	grid_world.cell_x_amount = 12
	grid_world.cell_y_amount = 12
	add_child(grid_world)

	power_network = PowerNetwork.new()
	power_network.grid_world = grid_world
	add_child(power_network)

	await _settle()

	await _test_basic_delivery()
	await _test_two_users_parallel()
	await _test_closed_switch()
	await _test_one_way_wire()
	await _test_detached_island()
	await _test_terminal_socket_turret_chain()
	await _test_series_chain()

	print("POWER TEST DONE: %d failure(s)" % _failures)
	get_tree().quit(1 if _failures > 0 else 0)


# ---------------------------------------------------------------------------
# Scenarios
# ---------------------------------------------------------------------------

# Callers: _ready.
# Behavior & Mutations: One supply, one wire, one 10 ohm user -> 12 V and 1.2 A.
func _test_basic_delivery() -> void:
	var supply := _spawn_power_entity(Vector2i(2, 5), 12.0, -1.0, false)
	_spawn_power_entity(Vector2i(3, 5), -1.0, -1.0, true)
	# The first user also passes power onward (like a Terminal), so the next scenario can branch after it.
	var user_entity := _spawn_power_entity(Vector2i(4, 5), -1.0, 10.0, true)
	await _settle()

	var user := _user_of(user_entity)
	_check_close("basic: voltage", user.delivered_voltage, 12.0)
	_check_close("basic: current", user.delivered_current, 1.2)
	_check_close("basic: supply current", _supply_of(supply).delivered_current, 1.2)


# Callers: _ready.
# Behavior & Mutations: Adds a second branch -> both users see 12 V, supply current doubles.
func _test_two_users_parallel() -> void:
	var supply := _supply_entity()
	_spawn_power_entity(Vector2i(5, 5), -1.0, -1.0, true)
	var user_b := _spawn_power_entity(Vector2i(6, 5), -1.0, 10.0, false)
	await _settle()

	_check_close("parallel: B voltage", _user_of(user_b).delivered_voltage, 12.0)
	_check_close("parallel: B current", _user_of(user_b).delivered_current, 1.2)
	_check_close("parallel: supply current", _supply_of(supply).delivered_current, 2.4)


# Callers: _ready.
# Behavior & Mutations: Opens the lever-style switch -> downstream branch loses power.
func _test_closed_switch() -> void:
	var switch := _passing_at(Vector2i(5, 5))
	var user_b := _user_at(Vector2i(6, 5))
	switch.set_open(false)
	power_network.request_recompute()
	await _settle()

	_check_close("switch open: B voltage", user_b.delivered_voltage, 0.0)
	_check_close("switch open: supply current", _supply_entity_supply().delivered_current, 1.2)

	switch.set_open(true)
	power_network.request_recompute()
	await _settle()


# Callers: _ready.
# Behavior & Mutations: Makes the middle wire one-way away from B -> B unreachable.
func _test_one_way_wire() -> void:
	var passing := _passing_at(Vector2i(5, 5))
	passing.output_mask = PowerPassingComponent.DIR_LEFT
	power_network.request_recompute()
	await _settle()

	var user_b := _user_at(Vector2i(6, 5))
	_check_close("one-way: B voltage", user_b.delivered_voltage, 0.0)

	passing.output_mask = PowerPassingComponent.DIR_ALL
	power_network.request_recompute()
	await _settle()


# Callers: _ready.
# Behavior & Mutations: An unconnected user island must stay at 0 V.
func _test_detached_island() -> void:
	var user_entity := _spawn_power_entity(Vector2i(9, 9), -1.0, 10.0, false)
	await _settle()
	_check_close("island: detached voltage", _user_of(user_entity).delivered_voltage, 0.0)


# Callers: _ready.
# Behavior & Mutations: Terminal next to a supply powers its sockets; a mounted turret turns on; removing the supply turns both off.
func _test_terminal_socket_turret_chain() -> void:
	var supply_entity := _spawn_power_entity(Vector2i(4, 8), 12.0, -1.0, false)

	var terminal: Terminal = TERMINAL_SCENE.instantiate()
	terminal.get_node("GridBody").snap_on_ready = false
	add_child(terminal)
	terminal.get_node("GridBody").grid_world = grid_world
	terminal.get_node("GridBody").occupy_at(Vector2i(5, 8))
	terminal.setup(TERMINAL_DATA, 42)
	await _settle()

	var socket: Socket = terminal.get_node("Sockets").get_child(0) as Socket
	_check("terminal: line powered", terminal.passing != null and terminal.passing.node_voltage > 0.0)
	_check("terminal: socket powered", socket != null and socket.powered)
	_check_close("terminal: socket voltage", socket.voltage if socket else 0.0, 12.0)

	var turret: BasicTurret = TURRET_SCENE.instantiate()
	turret.get_node("GridBody").snap_on_ready = false
	socket.add_child(turret)
	var mount: SocketMountComponent = turret.get_socket_mount()
	mount._attach_socket(socket)
	await _settle()

	var turret_user: PowerUserComponent = turret.get_power_user()
	_check_close("turret: mount voltage", mount.voltage, 12.0)
	_check("turret: powered while terminal is powered", turret._is_powered)
	_check("turret: owns a power user", turret_user != null)
	_check_close("turret: user voltage", turret_user.delivered_voltage if turret_user else 0.0, 12.0)
	_check_close("turret: user resistance", turret_user.resistance if turret_user else 0.0, 20.0)
	_check_close("turret: user current", turret_user.delivered_current if turret_user else 0.0, 0.6)

	_body_of(supply_entity).release()
	supply_entity.queue_free()
	await _settle()

	_check("turret: unpowered after supply removed", is_instance_valid(turret) and not turret._is_powered)
	_check_close("turret: user voltage after removal", turret_user.delivered_voltage if is_instance_valid(turret_user) else 0.0, 0.0)

	terminal.get_node("GridBody").release()
	terminal.queue_free()
	await _settle()


# Callers: _ready.
# Behavior & Mutations: supply -> terminal A -> terminal B (end). A is a bridge, so the two 10 ohm loads share 12 V in series.
func _test_series_chain() -> void:
	_spawn_power_entity(Vector2i(2, 10), 12.0, -1.0, false)
	_spawn_power_entity(Vector2i(3, 10), -1.0, -1.0, true)
	var terminal_a := _spawn_terminal(Vector2i(4, 10), 10.0)
	_spawn_power_entity(Vector2i(5, 10), -1.0, -1.0, true)
	var terminal_b := _spawn_terminal(Vector2i(6, 10), 10.0)
	await _settle()

	var user_a: PowerUserComponent = terminal_a.get_mounted_power_users()[0]
	var user_b: PowerUserComponent = terminal_b.get_mounted_power_users()[0]
	_check_close("series: A voltage", user_a.delivered_voltage, 6.0)
	_check_close("series: B voltage", user_b.delivered_voltage, 6.0)
	_check_close("series: A current", user_a.delivered_current, 0.6)
	_check_close("series: supply current", _supply_at(Vector2i(2, 10)).delivered_current, 0.6)


# ---------------------------------------------------------------------------
# Helpers
# ---------------------------------------------------------------------------

# Callers: scenarios.
# Behavior & Mutations: Instantiates a 1x1 terminal at cell with a fake mounted plugin of the given resistance.
func _spawn_terminal(cell: Vector2i, resistance: float) -> Terminal:
	var terminal: Terminal = TERMINAL_SCENE.instantiate()
	var body := _body_of(terminal)
	body.snap_on_ready = false
	add_child(terminal)
	body.grid_world = grid_world
	body.occupy_at(cell)
	terminal.setup(TERMINAL_DATA, 42)
	var socket: Socket = terminal.get_node("Sockets").get_child(0) as Socket
	var plugin := Node2D.new()
	var user := PowerUserComponent.new()
	user.name = "PowerUserComponent"
	user.resistance = resistance
	plugin.add_child(user)
	socket.add_child(plugin)
	socket.set_plugin(plugin)
	return terminal

# Callers: scenarios.
# Behavior & Mutations: Builds a 1x1 entity with optional supply/user/passing, places it on the grid.
func _spawn_power_entity(cell: Vector2i, supply_voltage: float, user_resistance: float, is_passing: bool) -> Node2D:
	var entity := Node2D.new()
	var body := GridBody.new()
	body.snap_on_ready = false
	entity.add_child(body)
	if supply_voltage >= 0.0:
		var supply := PowerSupplyComponent.new()
		supply.voltage = supply_voltage
		entity.add_child(supply)
	if is_passing:
		entity.add_child(PowerPassingComponent.new())
	if user_resistance > 0.0:
		var user := PowerUserComponent.new()
		user.resistance = user_resistance
		entity.add_child(user)
	add_child(entity)
	body.grid_world = grid_world
	body.occupy_at(cell)
	return entity


# Callers: scenarios.
# Behavior & Mutations: Waits two frames so the deferred solve runs.
func _settle() -> void:
	await get_tree().process_frame
	await get_tree().process_frame


func _supply_entity() -> Node2D:
	for child in get_children():
		if child is Node2D:
			for component in child.get_children():
				if component is PowerSupplyComponent:
					return child
	return null


func _supply_entity_supply() -> PowerSupplyComponent:
	var entity := _supply_entity()
	return _supply_of(entity) if entity else null


func _supply_at(cell: Vector2i) -> PowerSupplyComponent:
	var body := grid_world.get_body_at(cell)
	if body == null:
		return null
	for child in body.get_parent().get_children():
		if child is PowerSupplyComponent:
			return child
	return null


func _supply_of(entity: Node2D) -> PowerSupplyComponent:
	if entity == null:
		return null
	for child in entity.get_children():
		if child is PowerSupplyComponent:
			return child
	return null


func _body_of(entity: Node2D) -> GridBody:
	if entity == null:
		return null
	for child in entity.get_children():
		if child is GridBody:
			return child
	return null


func _user_of(entity: Node2D) -> PowerUserComponent:
	for child in entity.get_children():
		if child is PowerUserComponent:
			return child
	return null


func _user_at(cell: Vector2i) -> PowerUserComponent:
	var body := grid_world.get_body_at(cell)
	return _user_of(body.get_parent()) if body else null


func _passing_at(cell: Vector2i) -> PowerPassingComponent:
	var body := grid_world.get_body_at(cell)
	if body == null:
		return null
	for child in body.get_parent().get_children():
		if child is PowerPassingComponent:
			return child
	return null


func _check_close(label: String, actual: float, expected: float) -> void:
	_check(label, absf(actual - expected) <= 0.001, "actual=%s expected=%s" % [actual, expected])


func _check(label: String, ok: bool, detail: String = "") -> void:
	if ok:
		print("PASS %s" % label)
	else:
		_failures += 1
		print("FAIL %s %s" % [label, detail])
