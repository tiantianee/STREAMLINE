class_name DropShadowComponent extends Node
## Clones the parent entity's visual children into a silhouette shadow rendered
## with drop_shadow.gdshader (shadow_only mode), keeping the shadow in sync each frame.

@export_group("Shadow Visual")
## Color and opacity of the shadow silhouette.
@export var shadow_color: Color = Color(0.0, 0.0, 0.0, 0.35)
## Offset of the shadow in the entity's local space while placed.
@export var shadow_offset: Vector2 = Vector2(2.0, 4.0)
## Softness of the shadow edges (forwarded to the shader).
@export var blur_radius: float = 0.0
## Z index of the shadow container relative to the entity; 0 keeps it on the same layer as the entity (behind its visuals).
@export var shadow_z_index: int = 0
## Shader used to draw the silhouette.
@export var shadow_shader: Shader = preload("res://resources/shaders/drop_shadow.gdshader")
## Names of direct child nodes that should not cast a shadow.
@export var excluded_nodes: Array[String] = []

var _shadow_root: Node2D = null
var _shadow_pairs: Array[Dictionary] = []
var _draggable_body: DraggableBody = null


# Callers: Godot Engine (on node ready).
# Behavior & Mutations: Resolves the sibling DraggableBody and defers the shadow build so the entity finishes setup first.
func _ready() -> void:
	var entity := get_parent()
	if entity:
		_draggable_body = entity.get_node_or_null("DraggableBody") as DraggableBody
		if not _draggable_body:
			for child in entity.get_children():
				if child is DraggableBody:
					_draggable_body = child as DraggableBody
					break
	_build_shadow.call_deferred()


# Callers: Godot Engine (when node exits scene tree).
# Behavior & Mutations: Frees the shadow container and clears tracked source/clone pairs.
func _exit_tree() -> void:
	_clear_shadow()


# Callers: Godot Engine (every frame).
# Behavior & Mutations: Keeps shadow clones aligned with their source visuals (transform, frame, animation, size).
func _process(_delta: float) -> void:
	_sync_shadow()


# Callers: DropShadowComponent._ready (core/components/drop_shadow_component.gd).
# Behavior & Mutations: Creates _DropShadow under the entity and clones Sprite2D / AnimatedSprite2D / Polygon2D / NinePatchRect children with the shadow material.
func _build_shadow() -> void:
	var entity := get_parent() as Node2D
	if not entity or not shadow_shader:
		return
	_clear_shadow()

	_shadow_root = Node2D.new()
	_shadow_root.name = "_DropShadow"
	_shadow_root.z_index = shadow_z_index
	_shadow_root.position = shadow_offset
	entity.add_child(_shadow_root)
	# Keep the shadow on the entity's own layer, drawn right before its visuals.
	entity.move_child(_shadow_root, 0)

	var mat := ShaderMaterial.new()
	mat.shader = shadow_shader
	mat.set_shader_parameter("shadow_color", shadow_color)
	mat.set_shader_parameter("blur_radius", blur_radius)
	mat.set_shader_parameter("shadow_only", true)

	for child in entity.get_children():
		if child == _shadow_root or excluded_nodes.has(String(child.name)):
			continue
		if not _is_shadowable(child):
			continue
		var source := child as CanvasItem
		var clone := source.duplicate(0) as CanvasItem
		clone.name = "%s_Shadow" % source.name
		clone.set_script(null)
		clone.modulate = Color.WHITE
		clone.z_index = 0
		_apply_shadow_material(clone, mat)
		_shadow_root.add_child(clone)
		_shadow_pairs.append({"src": source, "dst": clone})


# Callers: DropShadowComponent._build_shadow (core/components/drop_shadow_component.gd).
# Behavior & Mutations: Returns true for visual node types that can be silhouetted by the shader.
func _is_shadowable(node: Node) -> bool:
	return node is Sprite2D or node is AnimatedSprite2D or node is Polygon2D or node is NinePatchRect


# Callers: DropShadowComponent._build_shadow (core/components/drop_shadow_component.gd).
# Behavior & Mutations: Assigns mat to node and every CanvasItem descendant so the whole clone renders as a silhouette; Controls ignore mouse input.
func _apply_shadow_material(node: Node, mat: ShaderMaterial) -> void:
	if node is CanvasItem:
		(node as CanvasItem).material = mat
	if node is Control:
		(node as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE
	for child in node.get_children():
		_apply_shadow_material(child, mat)


# Callers: DropShadowComponent._process (core/components/drop_shadow_component.gd).
# Behavior & Mutations: Offsets the shadow container, hides it while the entity is dragged (the drag shadow takes over), and syncs every valid source/clone pair.
func _sync_shadow() -> void:
	if not _shadow_root or not is_instance_valid(_shadow_root):
		return
	var entity := get_parent() as Node2D
	if entity:
		_shadow_root.position = shadow_offset.rotated(-entity.rotation)
	var is_dragging := is_instance_valid(_draggable_body) and _draggable_body.is_dragging()
	_shadow_root.visible = not is_dragging

	for pair in _shadow_pairs:
		var src: CanvasItem = pair["src"]
		var dst: CanvasItem = pair["dst"]
		if not is_instance_valid(src) or not is_instance_valid(dst):
			continue
		_sync_pair(src, dst)


# Callers: DropShadowComponent._sync_shadow (core/components/drop_shadow_component.gd).
# Behavior & Mutations: Copies visibility, transform, and texture/frame/animation state from source to clone.
func _sync_pair(src: CanvasItem, dst: CanvasItem) -> void:
	dst.visible = src.visible

	if src is Node2D and dst is Node2D:
		var src_2d := src as Node2D
		var dst_2d := dst as Node2D
		dst_2d.position = src_2d.position
		dst_2d.rotation = src_2d.rotation
		dst_2d.scale = src_2d.scale
	elif src is Control and dst is Control:
		var src_control := src as Control
		var dst_control := dst as Control
		dst_control.position = src_control.position
		dst_control.size = src_control.size
		if src is NinePatchRect and dst is NinePatchRect:
			var src_patch := src as NinePatchRect
			var dst_patch := dst as NinePatchRect
			dst_patch.texture = src_patch.texture
			dst_patch.patch_margin_left = src_patch.patch_margin_left
			dst_patch.patch_margin_top = src_patch.patch_margin_top
			dst_patch.patch_margin_right = src_patch.patch_margin_right
			dst_patch.patch_margin_bottom = src_patch.patch_margin_bottom

	if src is Sprite2D and dst is Sprite2D:
		var src_sprite := src as Sprite2D
		var dst_sprite := dst as Sprite2D
		dst_sprite.frame = src_sprite.frame
		dst_sprite.flip_h = src_sprite.flip_h
		dst_sprite.flip_v = src_sprite.flip_v
	elif src is AnimatedSprite2D and dst is AnimatedSprite2D:
		var src_anim := src as AnimatedSprite2D
		var dst_anim := dst as AnimatedSprite2D
		dst_anim.animation = src_anim.animation
		dst_anim.frame = src_anim.frame


# Callers: DropShadowComponent._exit_tree (core/components/drop_shadow_component.gd).
# Behavior & Mutations: Frees the shadow container and clears tracked pairs.
func _clear_shadow() -> void:
	_shadow_pairs.clear()
	if _shadow_root and is_instance_valid(_shadow_root):
		_shadow_root.queue_free()
	_shadow_root = null
