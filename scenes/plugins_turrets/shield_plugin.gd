class_name ShieldPlugin extends Plugins

@export var base_protection : float = 100
@export var interval: float = 30
@export var range: float = 20

@export var protection_area: Area2D

# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	pass # Replace with function body.

#A function to absorb the damage from other towers nearby
#Caused by: Plugins (Mountable Sockets)
#Mutates: base_protection 
func absorb_damage(damage: float, taken_by: Plugins):
	base_protection -= damage
	
# Called every frame. 'delta' is the elapsed time since the previous frame.
func _process(delta: float) -> void:
	pass
