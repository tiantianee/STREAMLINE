class_name Wire extends Node2D
## Thin root node — holds refs only. All behaviour lives in children.

@onready var sprite: Sprite2D = $Sprite2D
@onready var grid_body: GridBody = $GridBody
@onready var draggable_body: DraggableBody = $DraggableBody
@onready var energy: EnergyComponent = $EnergyComponent
@onready var tooltip: TooltipComponent = $TooltipComponent


func _ready() -> void:
	if energy:
		energy.charge_changed.connect(_on_charge_changed)
		_on_charge_changed(energy.charge)


func _on_charge_changed(new_charge: int) -> void:
	if sprite:
		sprite.modulate = Color.WHITE if new_charge > 0 else Color(0.55, 0.55, 0.6, 1.0)
