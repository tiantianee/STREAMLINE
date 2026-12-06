class_name UISoundComponent extends Node
## Plays click / hover SFX for every BaseButton under a root node, including dynamically spawned ones.

const CLICK_SFX: StringName = &"click"
const HOVER_SFX: StringName = &"hover"

## Root node searched for buttons. Defaults to this component's parent.
@export var root: Node

var _root: Node = null


# Callers: Godot Engine (on node ready).
# Behavior & Mutations: Resolves the root, hooks existing buttons, and listens for buttons added later.
func _ready() -> void:
	_root = root if root else get_parent()
	if _root == null:
		return
	_hook_buttons_in(_root)
	get_tree().node_added.connect(_on_node_added)


# Callers: Godot Engine (when node exits scene tree).
# Behavior & Mutations: Disconnects the tree node_added listener.
func _exit_tree() -> void:
	if get_tree() and get_tree().node_added.is_connected(_on_node_added):
		get_tree().node_added.disconnect(_on_node_added)


# Callers: UISoundComponent._ready (core/components/ui_sound_component.gd).
# Behavior & Mutations: Recursively hooks every BaseButton below node.
func _hook_buttons_in(node: Node) -> void:
	for child in node.get_children():
		_hook_button(child)
		_hook_buttons_in(child)


# Callers: SceneTree.node_added (dynamically spawned UI).
# Behavior & Mutations: Hooks a BaseButton that enters the tree under the root.
func _on_node_added(node: Node) -> void:
	if _root == null or not is_instance_valid(_root):
		return
	if node is BaseButton and (_root == node or _root.is_ancestor_of(node)):
		_hook_button(node)


# Callers: UISoundComponent._hook_buttons_in, UISoundComponent._on_node_added (core/components/ui_sound_component.gd).
# Behavior & Mutations: Connects pressed -> click and mouse_entered -> hover once.
func _hook_button(node: Node) -> void:
	var button := node as BaseButton
	if button == null:
		return
	if not button.pressed.is_connected(_play_click):
		button.pressed.connect(_play_click)
	if not button.mouse_entered.is_connected(_play_hover):
		button.mouse_entered.connect(_play_hover)


func _play_click() -> void:
	AudioManager.play_sfx(CLICK_SFX)


func _play_hover() -> void:
	AudioManager.play_sfx(HOVER_SFX)
