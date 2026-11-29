extends EntityComponent
class_name MovementComponent
## Base for movement strategies. Binds to an InputSource sibling or an explicit NodePath.


@export var input_source_path: NodePath
@export var auto_bind_input_source: bool = true

var _input_source: InputSource
var _move_input: Vector2 = Vector2.ZERO


func _ready() -> void:
	super._ready()
	if auto_bind_input_source:
		_bind_input_source()


func _bind_input_source() -> void:
	if input_source_path != NodePath():
		var node := get_node_or_null(input_source_path)
		if node is InputSource:
			_connect_input_source(node as InputSource)
			return
		push_warning("%s: input_source_path does not reference an InputSource." % name)

	var components := get_parent()
	if components == null:
		return
	for child in components.get_children():
		if child is InputSource:
			_connect_input_source(child as InputSource)
			return


func _connect_input_source(source: InputSource) -> void:
	if _input_source == source:
		return
	_disconnect_input_source()
	_input_source = source
	_move_input = source.move_input
	source.move_input_changed.connect(_on_move_input_changed)
	_on_input_source_bound(source)


func _disconnect_input_source() -> void:
	if _input_source == null:
		return
	if _input_source.move_input_changed.is_connected(_on_move_input_changed):
		_input_source.move_input_changed.disconnect(_on_move_input_changed)
	_input_source = null


func _on_move_input_changed(direction: Vector2) -> void:
	_move_input = direction


func _on_input_source_bound(_source: InputSource) -> void:
	pass


func _exit_tree() -> void:
	_disconnect_input_source()
