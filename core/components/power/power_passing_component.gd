class_name PowerPassingComponent
extends PowerComponent
## Grants an entity the ability to conduct electricity between adjacent GridWorld cells.
## Owns the cardinal port mask and the optional one-way output restriction.

const DIR_UP: int = 1
const DIR_RIGHT: int = 2
const DIR_DOWN: int = 4
const DIR_LEFT: int = 8
const DIR_ALL: int = 15

## Ports that can physically connect to a neighboring body.
@export_flags("Up:1", "Right:2", "Down:4", "Left:8") var connection_mask: int = DIR_ALL
## Ports allowed to emit power. A subset of connection_mask makes this conduit one-way.
@export_flags("Up:1", "Right:2", "Down:4", "Left:8") var output_mask: int = DIR_ALL
## Lever-style switch: false blocks conduction entirely.
@export var is_open: bool = true

## Voltage written by PowerNetwork for readouts and tooltips.
var node_voltage: float = 0.0


# Callers: Godot Engine (on node ready).
# Behavior & Mutations: Registers in the "power_passing" group and caches the GridBody.
func _ready() -> void:
	add_to_group("power_passing")
	super._ready()


# Callers: Lever.start_interaction, external setup.
# Behavior & Mutations: Sets the open/closed state and emits SignalBus.power_passing_changed when it differs.
func set_open(value: bool) -> void:
	if is_open == value:
		return
	is_open = value
	SignalBus.power_passing_changed.emit(self)


# Callers: PowerNetwork.recompute (core/terminal/PowerNetwork.gd).
# Behavior & Mutations: Stores the solved node voltage and emits SignalBus.power_node_voltage_changed on change.
func set_node_voltage(value: float) -> void:
	var next := maxf(value, 0.0)
	if is_equal_approx(node_voltage, next):
		return
	node_voltage = next
	SignalBus.power_node_voltage_changed.emit(self, node_voltage)


# Callers: Wire._update_connections, Lever._update_facing, PowerNetwork adjacency.
# Behavior & Mutations: Returns true when the given port can connect; no mutations.
func can_connect_dir(dir: Vector2i) -> bool:
	var bit := dir_to_bit(dir)
	return bit != 0 and (connection_mask & bit) != 0


# Callers: PowerNetwork adjacency (core/terminal/PowerNetwork.gd).
# Behavior & Mutations: Returns true when power may leave through dir; no mutations.
func can_output_to(dir: Vector2i) -> bool:
	if not is_open:
		return false
	var bit := dir_to_bit(dir)
	return bit != 0 and (output_mask & bit) != 0


# Callers: Wire, Lever, PowerNetwork (direction math).
# Behavior & Mutations: Converts a cardinal direction into its port bit; no mutations.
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
