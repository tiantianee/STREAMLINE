class_name TurretUpgradeResource extends Resource
## Defines a single plug-in upgrade perk that modifies a turret's stats or projectile.

@export var id: StringName = &""
@export var display_name: String = ""
@export_multiline var description: String = ""
@export var icon: Texture2D

@export_group("Stat Modifiers")
## Added to the turret's base damage (can be negative, e.g. -5 for AP Round).
@export var damage_bonus: float = 0.0
## Subtracted from the turret's shoot interval in seconds (positive = shoots faster, negative = shoots slower).
@export var interval_reduction: float = 0.0
## Added to the turret's detection/attack range radius.
@export var radius: float = 0.0
## Added to the turret's max health (can be negative, e.g. -15 for Neutron Steal).
@export var health_bonus: float = 0.0
## Added to the turret's critical hit chance as a 0..1 fraction (e.g. 0.05 = +5%).
@export var crit_chance_bonus: float = 0.0

@export_group("Percentage Multipliers")
## Multiplies total damage (e.g. 0.80 = -20% damage).
@export var damage_multiplier: float = 1.0
## Multiplies shoot interval (e.g. 0.85 = 15% faster, 1.20 = 20% slower).
@export var interval_multiplier: float = 1.0
## Multiplies total max health (e.g. 0.85 = -15% max HP).
@export var health_multiplier: float = 1.0
## Multiplies total range radius (e.g. 0.90 = -10% range).
@export var range_multiplier: float = 1.0

@export_group("Stat Overrides")
## If >= 0, replaces the turret's base interval (e.g. 0.02 for NATO Module).
@export var interval_override: float = -1.0
## If >= 0, replaces the turret's base range radius (e.g. 30.0 for Pump Action).
@export var range_override: float = -1.0

@export_group("Equip Rules")
## If non-empty, only ONE upgrade with this group name may be equipped per turret.
@export var exclusive_group: StringName = &""
## IDs of upgrades that cannot be equipped alongside this one.
@export var incompatible_ids: Array[StringName] = []

@export_group("Special Effects")
## Reusable UpgradeEffect Strategy Resources applied by UpgradeHandlerComponent.
@export var effects: Array[UpgradeEffect] = []

@export_group("Projectile Override")
## Optional: Replaces the bullet scene fired by the turret (leave empty if this upgrade only changes stats).
@export var bullet_scene: PackedScene

# For a special behaviour upgrades, make a function here. 
func on_before_fire():
	pass
	
func on_after_fire():
	pass
	
