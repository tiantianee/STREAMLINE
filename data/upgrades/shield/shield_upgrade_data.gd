class_name ShieldUpgradeResource
extends PluginUpgradeResource
## Defines a single plug-in upgrade perk that modifies a ShieldPlugin's stats or aura effects.

@export_group("Stat Modifiers")
## Added to the shield's protection HP pool.
@export var shield_protection: float = 0.0
## Subtracted from the shield's recharge interval in seconds.
@export var interval_reduction: float = 0.0
## Added to the shield's protection radius.
@export var radius: float = 0.0
## Added to the ShieldPlugin's own max HP.
@export var health_bonus: float = 0.0
## Bullet damage resistance for the ShieldPlugin itself (0..0.95, e.g. 0.15 = 15%).
@export_range(0.0, 0.95, 0.01) var bullet_resistance: float = 0.0
## If true, removes all Shield HP entirely (e.g. Healing Tempo).
@export var removes_shield_hp: bool = false

@export_group("Special Effects")
## Reusable ShieldEffect Strategy Resources applied by ShieldUpgradeHandlerComponent.
@export var effects: Array[ShieldEffect] = []
# For a special behaviour upgrades, make a function here. 
func on_before_fire():
	pass
	
func on_after_fire():
	pass
	
