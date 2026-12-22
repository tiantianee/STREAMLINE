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
## Property names to inspect and display in real-time from target_node (supports dot notation like "PowerUserComponent.delivered_voltage").
@export var debug_watch_properties: Array[String] = []
## Target node to inspect properties on. Defaults to parent if null.
@export var target_node: Node

@export_group("Custom UI")
## Optional custom Control node. If provided, displays this instead of the built-in panel.
@export var custom_tooltip: Control
## Optional Theme resource applied to the built-in tooltip panel (defaults to project/Godot Theme when unset).
@export var tooltip_theme: Theme

@export_group("Behavior")
@export var enabled: bool = true
## Delay in seconds before the tooltip appears on hover.
@export var hover_delay: float = 0.1
## Offset from mouse cursor in screen pixels.
@export var offset: Vector2 = Vector2(16, 16)
## Horizontal/vertical spacing in pixels when multiple tooltips are visible at once.
@export var multi_tooltip_gap: float = 8.0
## If true, tooltip position follows mouse movement continuously while hovered.
@export var follow_mouse: bool = true
## Optional interactive node that triggers hover. Auto-detected if null.
@export var trigger_node: Node

## Optional Callable that returns a Dictionary of live stats: func() -> Dictionary
var stats_provider: Callable

# ---------------------------------------------------------------------------
# Internal State
# ---------------------------------------------------------------------------

static var _active_tooltips: Array[TooltipComponent] = []
static var _next_show_order: int = 0

var _parent_node: Node = null
var _is_hovered: bool = false
var _hover_timer: float = 0.0
var _is_displaying: bool = false
var _show_order: int = 0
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


# Callers: Godot Engine (when node exits scene tree).
# Behavior & Mutations: Unregisters from _active_tooltips, relays layout to remaining tooltips, and frees _canvas_layer.
func _exit_tree() -> void:
	_unregister_active_tooltip()
	if _canvas_layer and is_instance_valid(_canvas_layer):
		_canvas_layer.queue_free()


func _process(delta: float) -> void:
	if not enabled:
		if _is_displaying:
			hide_tooltip()
		return

	# Fallback hit detection for Node2D if no Control/CollisionObject trigger is available
	if not trigger_node and _parent_node is Node2D:
		var over := _check_node2d_mouse_over() and not _is_pointer_over_ui()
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


# Callers: TooltipComponent._process or external callers.
# Behavior & Mutations: Displays tooltip, registers in _active_tooltips, and lays out active tooltips side by side.
func show_tooltip() -> void:
	tooltip_about_to_show.emit()
	_is_displaying = true
	_next_show_order += 1
	_show_order = _next_show_order
	_refresh_content()
	_update_live_stats()
	var target_ctrl := _get_tooltip_control()
	if target_ctrl:
		target_ctrl.visible = true
		target_ctrl.reset_size()
	_register_active_tooltip()
	_update_position()
	tooltip_shown.emit()


# Callers: TooltipComponent._process, TooltipComponent._on_hover_exited (core/components/tooltip_component.gd).
# Behavior & Mutations: Hides tooltip, removes from _active_tooltips, and reflows remaining tooltips.
func hide_tooltip() -> void:
	_is_displaying = false
	_hover_timer = 0.0
	_unregister_active_tooltip()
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

# Callers: TooltipComponent._ready (core/components/tooltip_component.gd).
# Behavior & Mutations: Builds the TooltipPanel CanvasLayer using tooltip_theme or Godot's default Theme.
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

	_tooltip_panel = PanelContainer.new()
	_tooltip_panel.name = "TooltipPanel"
	_tooltip_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tooltip_panel.visible = false
	if tooltip_theme:
		_tooltip_panel.theme = tooltip_theme

	var vbox := VBoxContainer.new()
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tooltip_panel.add_child(vbox)

	# Title
	_title_label = Label.new()
	_title_label.name = "TitleLabel"
	vbox.add_child(_title_label)

	# Divider
	_divider = HSeparator.new()
	vbox.add_child(_divider)

	# Description
	_desc_label = Label.new()
	_desc_label.name = "DescLabel"
	_desc_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_desc_label.custom_minimum_size = Vector2(160, 0)
	vbox.add_child(_desc_label)

	# Stats Container
	_stats_container = VBoxContainer.new()
	_stats_container.name = "StatsContainer"
	vbox.add_child(_stats_container)

	# Debug Container
	_debug_container = VBoxContainer.new()
	_debug_container.name = "DebugContainer"
	vbox.add_child(_debug_container)

	_debug_sep = HSeparator.new()
	_debug_sep.visible = false
	_debug_container.add_child(_debug_sep)

	_debug_header = Label.new()
	_debug_header.text = "[DEBUG INFO]"
	_debug_header.visible = false
	_debug_container.add_child(_debug_header)

	_canvas_layer.add_child(_tooltip_panel)


# Callers: TooltipComponent.show_tooltip, TooltipComponent._process (core/components/tooltip_component.gd).
# Behavior & Mutations: Triggers shared side-by-side layout for all active tooltips (or single-tooltip layout when follow_mouse is off).
func _update_position() -> void:
	var vp := get_viewport()
	if not vp:
		return
	if follow_mouse:
		_layout_active_tooltips(vp)
		return

	var target_ctrl := _get_tooltip_control()
	if not target_ctrl:
		return
	var mouse_screen := vp.get_mouse_position()
	var pos := mouse_screen + offset
	var vp_size := vp.get_visible_rect().size
	var tt_size := _get_control_size(target_ctrl)
	if pos.x + tt_size.x > vp_size.x - 4.0:
		pos.x = mouse_screen.x - tt_size.x - offset.x
	if pos.y + tt_size.y > vp_size.y - 4.0:
		pos.y = mouse_screen.y - tt_size.y - offset.y
	pos.x = maxf(pos.x, 4.0)
	pos.y = maxf(pos.y, 4.0)
	target_ctrl.position = pos


# Callers: TooltipComponent.show_tooltip, TooltipComponent._update_position (core/components/tooltip_component.gd).
# Behavior & Mutations: Returns the active custom_tooltip or built-in _tooltip_panel; no state mutations.
func _get_tooltip_control() -> Control:
	return custom_tooltip if custom_tooltip else _tooltip_panel


# Callers: TooltipComponent._update_position, TooltipComponent._layout_active_tooltips.
# Behavior & Mutations: Returns current Control size, falling back to combined minimum size before first layout; no state mutations.
func _get_control_size(ctrl: Control) -> Vector2:
	var sz := ctrl.size
	if sz.x <= 0.0 or sz.y <= 0.0:
		sz = ctrl.get_combined_minimum_size()
	return sz


# Callers: TooltipComponent.show_tooltip (core/components/tooltip_component.gd).
# Behavior & Mutations: Adds this tooltip to _active_tooltips if not already registered.
func _register_active_tooltip() -> void:
	if not _active_tooltips.has(self):
		_active_tooltips.append(self)


# Callers: TooltipComponent.hide_tooltip, TooltipComponent._exit_tree (core/components/tooltip_component.gd).
# Behavior & Mutations: Removes this tooltip from _active_tooltips and reflows remaining tooltips.
func _unregister_active_tooltip() -> void:
	if _active_tooltips.has(self):
		_active_tooltips.erase(self)
	if is_inside_tree():
		var vp := get_viewport()
		if vp:
			_layout_active_tooltips(vp)


# Callers: TooltipComponent._update_position, TooltipComponent._unregister_active_tooltip.
# Behavior & Mutations: Positions all active follow_mouse tooltips side-by-side without overlapping and within viewport bounds.
static func _layout_active_tooltips(vp: Viewport) -> void:
	var valid: Array[TooltipComponent] = []
	for tt in _active_tooltips:
		if is_instance_valid(tt) and tt.is_inside_tree() and tt._is_displaying and tt.follow_mouse:
			if tt._get_tooltip_control() != null:
				valid.append(tt)
	_active_tooltips = valid
	if valid.is_empty():
		return

	valid.sort_custom(func(a: TooltipComponent, b: TooltipComponent) -> bool:
		var az := (a._parent_node as CanvasItem).z_index if a._parent_node is CanvasItem else 0
		var bz := (b._parent_node as CanvasItem).z_index if b._parent_node is CanvasItem else 0
		if az != bz:
			return az > bz
		return a._show_order < b._show_order
	)

	var vp_size := vp.get_visible_rect().size
	var mouse_screen := vp.get_mouse_position()
	var anchor := valid[0]
	var gap := anchor.multi_tooltip_gap

	var sizes: Array[Vector2] = []
	var total_w := 0.0
	var max_h := 0.0
	for i in range(valid.size()):
		var ctrl := valid[i]._get_tooltip_control()
		var sz := valid[i]._get_control_size(ctrl)
		sizes.append(sz)
		total_w += sz.x
		if i > 0:
			total_w += gap
		max_h = maxf(max_h, sz.y)

	var start_x := mouse_screen.x + anchor.offset.x
	if start_x + total_w > vp_size.x - 4.0:
		start_x = maxf(4.0, mouse_screen.x - anchor.offset.x - total_w)

	var start_y := mouse_screen.y + anchor.offset.y
	if start_y + max_h > vp_size.y - 4.0:
		start_y = maxf(4.0, mouse_screen.y - anchor.offset.y - max_h)

	var cur_x := start_x
	var cur_y := start_y
	var row_h := 0.0
	for i in range(valid.size()):
		var ctrl := valid[i]._get_tooltip_control()
		var sz := sizes[i]
		if cur_x > start_x and cur_x + sz.x > vp_size.x - 4.0:
			cur_x = 4.0
			cur_y += row_h + gap
			row_h = 0.0
		var clamped_x := clampf(cur_x, 4.0, maxf(4.0, vp_size.x - sz.x - 4.0))
		var clamped_y := clampf(cur_y, 4.0, maxf(4.0, vp_size.y - sz.y - 4.0))
		ctrl.position = Vector2(clamped_x, clamped_y)
		cur_x += sz.x + gap
		row_h = maxf(row_h, sz.y)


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
	var should_refresh := false
	if stats_provider.is_valid():
		var live: Dictionary = stats_provider.call()
		for k in live:
			custom_stats[k] = live[k]
		should_refresh = true
	if target_node != null and is_instance_valid(target_node) and target_node.has_method("get_power_stats"):
		should_refresh = true
	if should_refresh:
		_refresh_stats()


func _refresh_stats() -> void:
	if not _stats_container:
		return

	# Custom stats plus live power readout from the target (if it exposes one).
	var display_stats: Dictionary = custom_stats.duplicate()
	var power_stats := _get_power_stats()
	for k in power_stats:
		display_stats[k] = power_stats[k]

	# Remove obsolete keys
	var to_remove: Array[String] = []
	for k: String in _stat_labels:
		if not display_stats.has(k):
			to_remove.append(k)
	for k in to_remove:
		_stat_labels[k].queue_free()
		_stat_labels.erase(k)

	# Update or add keys
	for k in display_stats:
		var lbl: Label = _stat_labels.get(k, null)
		if not lbl:
			lbl = Label.new()
			lbl.name = "Stat_" + str(k).validate_node_name()
			_stats_container.add_child(lbl)
			_stat_labels[k] = lbl
		lbl.text = "%s: %s" % [k, str(display_stats[k])]


# Callers: TooltipComponent._refresh_stats (core/components/tooltip_component.gd).
# Behavior & Mutations: Asks the hovered target for live power stats; no state mutations.
func _get_power_stats() -> Dictionary:
	var node: Node = target_node if target_node != null else _parent_node
	if node == null or not is_instance_valid(node) or not node.has_method("get_power_stats"):
		return {}
	var stats: Variant = node.call("get_power_stats")
	return stats if stats is Dictionary else {}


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
	
	
func _is_pointer_over_ui() -> bool:
	var vp := get_viewport()
	if vp == null:
		return false
	var hovered := vp.gui_get_hovered_control()
	return hovered != null and hovered.is_visible_in_tree()
