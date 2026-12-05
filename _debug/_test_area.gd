extends Node2D

#Preloading the terminal scene and the terminal resource data
const TERMINAL_SCENE := preload("res://scenes/player/terminal.tscn")
const DATA_2X2 := preload("res://data/terminals/terminal_2x2.tres")
const TURRET_SCENE := preload("uid://dgluad4xxhnpb")
const SHIELD_SCENE := preload("uid://cesx30sah1k40")
@onready var upgrade_panel = $%UpgradePanel
@onready var currency_component = $%CurrencyComponent

func _ready() -> void:
	spawn_turret(Vector2(0,250))
	spawn_turret(Vector2(0,300))
	spawn_terminal2x2(Vector2(0,0))
	spawn_terminal2x2(Vector2(0,0))
	spawn_shield(Vector2(0,350))
	var now_bal = currency_component.reduce_balance(10)
	print("Balance now: ", now_bal)

func spawn_terminal2x2(spawn_pos: Vector2) -> Terminal:
	var t: Terminal = TERMINAL_SCENE.instantiate()
	add_child(t)
	t.global_position = spawn_pos
	
	# Must be called AFTER add_child(t) so @onready node references inside Terminal are ready
	t.setup(DATA_2X2, randi())
	return t

func spawn_turret(spawn_pos: Vector2) -> BasicTurret:
	var turret: BasicTurret = TURRET_SCENE.instantiate()
	add_child(turret)
	turret.global_position = spawn_pos
	
	return turret
	
func spawn_shield(spawn_pos: Vector2) -> ShieldPlugin:
	var shield_plugin: ShieldPlugin = SHIELD_SCENE.instantiate()
	add_child(shield_plugin)
	shield_plugin.global_position = spawn_pos
	
	return shield_plugin
	
# Called every frame. 'delta' is the elapsed time since the previous frame.
func _process(delta: float) -> void:
	pass
