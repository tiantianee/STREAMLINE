class_name PluginUpgradeResource
extends Resource
## Shared base Resource for all equippable plugin upgrades (Turret, Shield, and EX Slot Expanders).

@export var id: StringName = &""
@export var display_name: String = ""
@export_multiline var description: String = ""
@export var icon: Texture2D

@export_group("Equip Rules")
## If non-empty, only ONE upgrade with this group name may be equipped per plugin.
@export var exclusive_group: StringName = &""
## IDs of upgrades that cannot be equipped alongside this one.
@export var incompatible_ids: Array[StringName] = []
