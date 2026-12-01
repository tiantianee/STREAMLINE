class_name TooltipComponent extends Node
## General-purpose tooltip component. Displays information on hover.
## Supports rich titles/descriptions, key-value stats, custom UI controls, and live debug property watching.

signal tooltip_about_to_show()
signal tooltip_shown()
signal tooltip_hidden()

@export_group("Tooltip Content")
@export var title: String = ""
@export_multiline var description: String = ""
## Key-value pairs displayed as formatted stats (e.g. {"Health": "100/100", "Cost": "10"}).
@export var custom_stats: Dictionary = {}

@export_group("Debug")
## If true, displays live watched properties and debug info in the tooltip.
@export var debug_mode: bool = false
## Property names to inspect and display in real-time from target_node (supports dot notation like "energy.charge").
@export var debug_watch_properties: Array[String] = []
## Target node to inspect properties on. Defaults to parent if null.
@export var target_node: Node

@export_group("Custom UI")
## Optional custom Control node. If provided, displays this instead of the built-in panel.
@export var custom_tooltip: Control

@export_group("Behavior")
@export var enabled: bool = true
## Delay in seconds before the tooltip appears on hover.
@export var hover_delay: float = 0.1
## Offset from mouse cursor in screen pixels.
@export var offset: Vector2 = Vector2(16, 16)
## If true, tooltip position follows mouse movement continuously while hovered.
@export var follow_mouse: bool = true
## Optional interactive node that triggers hover. Auto-detected if null.
@export var trigger_node: Node

## Optional Callable that returns a Dictionary of live stats: func() -> Dictionary
var stats_provider: Callable

# ---------------------------------------------------------------------------
# Internal State
# ---------------------------------------------------------------------------

var _parent_node: Node = null
var _is_hovered: bool = false
var _hover_timer: float = 0.0
var _is_displaying: bool = false
var _dynamic_debug_watches: Dictionary = {}

# Built-in UI nodes
var _canvas_layer: CanvasLayer = null
var _tooltip_panel: PanelContainer = null
var _title_label: Label = null
var _divider: HSeparator = null
var _desc_label: Label = null
var _stats_container: VBoxContainer = null
var _debug_container: VBoxContainer = null
var _stat_labels: Dictionary = {}
var _debug_labels: Dictionary = {}
var _debug_header: Label = null
var _debug_sep: HSeparator = null


func _ready() -> void:
	_parent_node = get_parent()
	if not target_node:
		target_node = _parent_node
	_setup_canvas()
	_resolve_trigger()


func _exit_tree() -> void:
	if _canvas_layer and is_instance_valid(_canvas_layer):
		_canvas_layer.queue_free()


func _process(delta: float) -> void:
	if not enabled:
		if _is_displaying:
			hide_tooltip()
		return

	# Fallback hit detection for Node2D if no Control/CollisionObject trigger is available
	if not trigger_node and _parent_node is Node2D:
		var over := _check_node2d_mouse_over()
		if over and not _is_hovered:
			_on_hover_entered()
		elif not over and _is_hovered:
			_on_hover_exited()

	if _is_hovered and not _is_displaying:
		_hover_timer += delta
		if _hover_timer >= hover_delay:
			show_tooltip()

	if _is_displaying:
		if follow_mouse:
			_update_position()
		_update_live_stats()
		if debug_mode or not _dynamic_debug_watches.is_empty():
			_refresh_debug_info()


# ---------------------------------------------------------------------------
# Public API
# ---------------------------------------------------------------------------

func set_title(text: String) -> void:
	title = text
	_refresh_content()


func set_description(text: String) -> void:
	description = text
	_refresh_content()


func set_stat(key: String, val: Variant) -> void:
	custom_stats[key] = val
	_refresh_stats()


func remove_stat(key: String) -> void:
	custom_stats.erase(key)
	_refresh_stats()


func clear_stats() -> void:
	custom_stats.clear()
	_refresh_stats()


## Adds a dynamic debug watch that executes a Callable getter each frame.
func add_debug_watch(key: String, getter: Callable) -> void:
	_dynamic_debug_watches[key] = getter


func remove_debug_watch(key: String) -> void:
	_dynamic_debug_watches.erase(key)
	if _debug_labels.has(key):
		_debug_labels[key].queue_free()
		_debug_labels.erase(key)


func show_tooltip() -> void:
	tooltip_about_to_show.emit()
	_is_displaying = true
	_refresh_content()
	_update_live_stats()
	_update_position()
	if custom_tooltip:
		custom_tooltip.visible = true
	elif _tooltip_panel:
		_tooltip_panel.visible = true
	tooltip_shown.emit()


func hide_tooltip() -> void:
	_is_displaying = false
	_hover_timer = 0.0
	if custom_tooltip:
		custom_tooltip.visible = false
	elif _tooltip_panel:
		_tooltip_panel.visible = false
	tooltip_hidden.emit()


# ---------------------------------------------------------------------------
# Trigger & Hover Events
# ---------------------------------------------------------------------------

func _resolve_trigger() -> void:
	if not trigger_node and _parent_node:
		if _parent_node is Control:
			trigger_node = _parent_node
		else:
			var visual := _parent_node.get_node_or_null("Visual")
			if visual is Control:
				trigger_node = visual
			elif _parent_node is CollisionObject2D:
				trigger_node = _parent_node

	if trigger_node is Control:
		var ctrl := trigger_node as Control
		if ctrl.mouse_filter == Control.MOUSE_FILTER_IGNORE:
			ctrl.mouse_filter = Control.MOUSE_FILTER_PASS
		ctrl.mouse_entered.connect(_on_hover_entered)
		ctrl.mouse_exited.connect(_on_hover_exited)
	elif trigger_node is CollisionObject2D:
		var col := trigger_node as CollisionObject2D
		col.input_pickable = true
		col.mouse_entered.connect(_on_hover_entered)
		col.mouse_exited.connect(_on_hover_exited)


func _on_hover_entered() -> void:
	_is_hovered = true
	_hover_timer = 0.0


func _on_hover_exited() -> void:
	_is_hovered = false
	_hover_timer = 0.0
	hide_tooltip()


func _check_node2d_mouse_over() -> bool:
	var p2d := _parent_node as Node2D
	if not p2d:
		return false
	var mouse_world := p2d.get_global_mouse_position()
	# Check GridBody footprint if available
	var gb := p2d.get_node_or_null("GridBody")
	var w := 32.0
	var h := 32.0
	if gb:
		w = float(gb.get("cell_x_amount") * gb.get("cell_size"))
		h = float(gb.get("cell_y_amount") * gb.get("cell_size"))
	var sprite := p2d.get_node_or_null("Sprite2D") as Sprite2D
	if sprite and not sprite.centered:
		return Rect2(p2d.global_position, Vector2(w, h)).has_point(mouse_world)
	return Rect2(p2d.global_position - Vector2(w, h) * 0.5, Vector2(w, h)).has_point(mouse_world)


# ---------------------------------------------------------------------------
# Built-in UI Setup & Positioning
# ---------------------------------------------------------------------------

func _setup_canvas() -> void:
	_canvas_layer = CanvasLayer.new()
	_canvas_layer.name = "_TooltipCanvas"
	_canvas_layer.layer = 120
	add_child(_canvas_layer)

	if custom_tooltip:
		if custom_tooltip.get_parent():
			custom_tooltip.get_parent().remove_child(custom_tooltip)
		_canvas_layer.add_child(custom_tooltip)
		custom_tooltip.visible = false
		return

	# Built-in sleek dark panel
	_tooltip_panel = PanelContainer.new()
	_tooltip_panel.name = "TooltipPanel"
	_tooltip_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tooltip_panel.visible = false

	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.08, 0.1, 0.14, 0.94)
	style.border_color = Color(0.25, 0.35, 0.5, 0.8)
	style.set_border_width_all(1)
	style.set_corner_radius_all(4)
	style.content_margin_left = 10
	style.content_margin_top = 8
	style.content_margin_right = 10
	style.content_margin_bottom = 8
	_tooltip_panel.add_theme_stylebox_override("panel", style)

	var vbox := VBoxContainer.new()
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_theme_constant_override("separation", 4)
	_tooltip_panel.add_child(vbox)

	# Title
	_title_label = Label.new()
	_title_label.name = "TitleLabel"
	_title_label.add_theme_color_override("font_color", Color(0.38, 0.78, 1.0))
	_title_label.add_theme_font_size_override("font_size", 13)
	vbox.add_child(_title_label)

	# Divider
	_divider = HSeparator.new()
	_divider.add_theme_constant_override("separation", 2)
	vbox.add_child(_divider)

	# Description
	_desc_label = Label.new()
	_desc_label.name = "DescLabel"
	_desc_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_desc_label.custom_minimum_size = Vector2(160, 0)
	_desc_label.add_theme_color_override("font_color", Color(0.85, 0.88, 0.92))
	_desc_label.add_theme_font_size_override("font_size", 11)
	vbox.add_child(_desc_label)

	# Stats Container
	_stats_container = VBoxContainer.new()
	_stats_container.name = "StatsContainer"
	_stats_container.add_theme_constant_override("separation", 2)
	vbox.add_child(_stats_container)

	# Debug Container
	_debug_container = VBoxContainer.new()
	_debug_container.name = "DebugContainer"
	_debug_container.add_theme_constant_override("separation", 2)
	vbox.add_child(_debug_container)

	_debug_sep = HSeparator.new()
	_debug_sep.visible = false
	_debug_container.add_child(_debug_sep)

	_debug_header = Label.new()
	_debug_header.text = "[DEBUG INFO]"
	_debug_header.add_theme_color_override("font_color", Color(0.9, 0.5, 0.2))
	_debug_header.add_theme_font_size_override("font_size", 10)
	_debug_header.visible = false
	_debug_container.add_child(_debug_header)

	_canvas_layer.add_child(_tooltip_panel)


func _update_position() -> void:
	var target_ctrl := custom_tooltip if custom_tooltip else _tooltip_panel
	if not target_ctrl:
		return

	var vp := get_viewport()
	if not vp:
		return

	var mouse_screen := vp.get_mouse_position()
	var pos := mouse_screen + offset
	var vp_size := vp.get_visible_rect().size
	var tt_size := target_ctrl.size

	# Clamp to viewport bounds
	if pos.x + tt_size.x > vp_size.x - 4.0:
		pos.x = mouse_screen.x - tt_size.x - offset.x
	if pos.y + tt_size.y > vp_size.y - 4.0:
		pos.y = mouse_screen.y - tt_size.y - offset.y

	pos.x = maxf(pos.x, 4.0)
	pos.y = maxf(pos.y, 4.0)
	target_ctrl.position = pos


# ---------------------------------------------------------------------------
# Content Refresh
# ---------------------------------------------------------------------------

func _refresh_content() -> void:
	if custom_tooltip or not _tooltip_panel:
		return

	# Title
	if title.is_empty():
		_title_label.visible = false
		_divider.visible = false
	else:
		_title_label.text = title
		_title_label.visible = true
		_divider.visible = true

	# Description
	if description.is_empty():
		_desc_label.visible = false
	else:
		_desc_label.text = description
		_desc_label.visible = true

	_refresh_stats()
	_refresh_debug_info()


func _update_live_stats() -> void:
	if stats_provider.is_valid():
		var live: Dictionary = stats_provider.call()
		for k in live:
			custom_stats[k] = live[k]
		_refresh_stats()


func _refresh_stats() -> void:
	if not _stats_container:
		return

	# Remove obsolete keys
	var to_remove: Array[String] = []
	for k: String in _stat_labels:
		if not custom_stats.has(k):
			to_remove.append(k)
	for k in to_remove:
		_stat_labels[k].queue_free()
		_stat_labels.erase(k)

	# Update or add keys
	for k in custom_stats:
		var lbl: Label = _stat_labels.get(k, null)
		if not lbl:
			lbl = Label.new()
			lbl.name = "Stat_" + str(k).validate_node_name()
			lbl.add_theme_color_override("font_color", Color(0.7, 0.82, 0.95))
			lbl.add_theme_font_size_override("font_size", 10)
			_stats_container.add_child(lbl)
			_stat_labels[k] = lbl
		lbl.text = "%s: %s" % [k, str(custom_stats[k])]


func _refresh_debug_info() -> void:
	if not _debug_container:
		return

	var has_debug := debug_mode or not _dynamic_debug_watches.is_empty()
	if _debug_sep:
		_debug_sep.visible = has_debug
	if _debug_header:
		_debug_header.visible = has_debug

	if not has_debug:
		return

	# Properties from debug_watch_properties
	if target_node:
		for prop in debug_watch_properties:
			var val = _resolve_property_path(target_node, prop)
			var lbl: Label = _debug_labels.get(prop, null)
			if not lbl:
				lbl = Label.new()
				lbl.add_theme_color_override("font_color", Color(0.95, 0.85, 0.4))
				lbl.add_theme_font_size_override("font_size", 10)
				_debug_container.add_child(lbl)
				_debug_labels[prop] = lbl
			lbl.text = "• %s: %s" % [prop, str(val)]

	# Dynamic callable watches
	for key in _dynamic_debug_watches:
		var fn: Callable = _dynamic_debug_watches[key]
		var val = fn.call() if fn.is_valid() else "<invalid>"
		var lbl: Label = _debug_labels.get(key, null)
		if not lbl:
			lbl = Label.new()
			lbl.add_theme_color_override("font_color", Color(0.5, 0.9, 0.6))
			lbl.add_theme_font_size_override("font_size", 10)
			_debug_container.add_child(lbl)
			_debug_labels[key] = lbl
		lbl.text = "• %s: %s" % [key, str(val)]


func _resolve_property_path(root: Object, path: String) -> Variant:
	if not root:
		return null
	var parts := path.split(".")
	var cur: Variant = root
	for p in parts:
		if not cur is Object:
			return null
		var obj := cur as Object
		if p.ends_with("()"):
			var method_name := p.trim_suffix("()")
			if obj.has_method(method_name):
				cur = obj.call(method_name)
			else:
				return null
		else:
			var val = obj.get(p)
			if val == null and obj is Node:
				var child := (obj as Node).get_node_or_null(NodePath(p))
				if child:
					val = child
			cur = val
	return cur
