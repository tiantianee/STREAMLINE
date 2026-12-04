class_name ShieldUpgradeResource extends Resource
## Defines a single plug-in upgrade perk that modifies a turret's stats or projectile.

@export var id: StringName = &""
@export var display_name: String = ""
@export var icon: Texture2D

@export_group("Stat Modifiers")
## Added to the turret's base damage (can be negative, e.g. -1 for Laser).
@export var shield_protection: float = 0.0
## Subtracted from the turret's shoot interval in seconds (positive = shoots faster, negative = shoots slower).
@export var interval_reduction: float = 0.0
@export var radius: float = 0.0

@export_group("Projectile Override")
## Optional: Replaces the bullet scene fired by the turret (leave empty if this upgrade only changes stats).
@export var bullet_scene: PackedScene

# For a special behaviour upgrades, make a function here. 
func on_before_fire():
	pass
	
func on_after_fire():
	pass
	
