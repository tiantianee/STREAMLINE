class_name HealthIndicator extends TextureProgressBar
## Draws a health bar for a Health or HealthComponent. Updates only when health changes.

## Default red HP fill plus its background and frame overlay.
const DEFAULT_BACK_TEXTURE: Texture2D = preload("res://assets/texture/hpback.png")
const DEFAULT_FILL_TEXTURE: Texture2D = preload("res://assets/texture/hpfill.png")
const DEFAULT_OVER_TEXTURE: Texture2D = preload("res://assets/texture/hpover.png")

## Assign either a Health or a HealthComponent node.
@export var health_component: Node
## Hide the bar while at full health.
@export var hide_when_full: bool = false
## Optional fill override (red HP by default).
@export var fill_texture: Texture2D
## Optional background override.
@export var background_texture: Texture2D
## Optional frame overlay override.
@export var over_texture: Texture2D


## Caller: Godot, once, when the indicator enters the tree (as a child of the turret, shield or enemy).
## Mutates: textures, range, value, visible; connects the health change signal; hides the bar on error.
func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_under = background_texture if background_texture != null else DEFAULT_BACK_TEXTURE
	texture_progress = fill_texture if fill_texture != null else DEFAULT_FILL_TEXTURE
	texture_over = over_texture if over_texture != null else DEFAULT_OVER_TEXTURE
	min_value = 0.0
	value = 0.0

	if health_component == null:
		health_component = _find_health_sibling()

	if health_component is Health:
		health_component.changed.connect(_on_health_changed)
		_on_health_changed(health_component.hp, health_component.max_hp)
	elif health_component is HealthComponent:
		health_component.health_changed.connect(_on_health_changed)
		_on_health_changed(health_component.current_health, health_component.max_health)
	else:
		push_error("%s: assign a Health or HealthComponent; hiding." % name)
		hide()


## Caller: _ready() in this file.
## Mutates: nothing; returns the first Health or HealthComponent under the parent, else null.
func _find_health_sibling() -> Node:
	var parent := get_parent()
	if parent == null:
		return null
	for child in parent.get_children():
		if child is Health or child is HealthComponent:
			return child
	return null


## Caller: Health.changed (health.gd) or HealthComponent.health_changed (health_component.gd), and _ready() for the first draw.
## Mutates: max_value, value, visible (hidden at full health if hide_when_full).
func _on_health_changed(current: float, maximum: float) -> void:
	if maximum <= 0.0:
		hide()
		return
	max_value = maximum
	value = clampf(current, 0.0, maximum)
	visible = not (hide_when_full and current >= maximum)
