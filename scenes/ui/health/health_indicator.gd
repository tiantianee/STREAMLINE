class_name HealthIndicator extends Label
## Shows "hp / max" for a Health component. Updates only when health changes.

@export var health_component: Health
## Hide the label while at full health.
@export var hide_when_full: bool = false


func _ready() -> void:
	# Fallback: use a sibling named "Health" if nothing was assigned.
	if health_component == null:
		health_component = get_parent().get_node_or_null("Health") as Health
	if health_component == null:
		push_error("%s: no Health assigned; hiding." % name)
		hide()
		return

	health_component.changed.connect(_on_health_changed)
	# Health may have emitted `changed` in its own _ready before we connected,
	# so draw the current value once.
	_on_health_changed(health_component.hp, health_component.max_hp)


func _on_health_changed(current: float, maximum: float) -> void:
	text = "%d / %d" % [ceili(current), ceili(maximum)]
	visible = not (hide_when_full and current >= maximum)
