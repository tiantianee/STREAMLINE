class_name HealthIndicator extends Label
## Shows "hp / max" for a Health or HealthComponent. Updates only when health changes.

## Assign either a Health or a HealthComponent node.
@export var health_component: Node
## Hide the label while at full health.
@export var hide_when_full: bool = false


## Caller: Godot, once, when health_indicator.tscn enters the tree (as a child of the turret or enemy).
## Mutates: health_component (fallback lookup); connects its change signal; text, visible; hides the label on error.
func _ready() -> void:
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
## Mutates: text ("hp / max"), visible (hidden at full health if hide_when_full).
func _on_health_changed(current: float, maximum: float) -> void:
	text = "%d / %d" % [ceili(current), ceili(maximum)]
	visible = not (hide_when_full and current >= maximum)
