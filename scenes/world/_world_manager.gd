extends Node
## Plays the intro (diagonal curtain wipe, then title out + HUD in on menu click)
## and starts the prep wave once the HUD animation has finished.

## Library key of the intro title fade-out animation.
const TITLE_OUT_ANIM := &"title_out"
## Library key of the animation that slides the HUD in.
const UI_IN_ANIM := &"UI_in"

@export_group("Curtain Transition")
## Seconds the wipe animation takes.
@export var curtain_duration: float = 1.0
## Delay before the wipe starts, so slow startup frames don't eat the animation.
@export var curtain_start_delay: float = 0.1
## Softness of the wipe edge, in UV units.
@export var curtain_edge_softness: float = 0
## Shader progress at the start of the animation (0 = fully covered).
@export var curtain_start_progress: float = 0.0
## Shader progress at the end of the animation (1 = fully wiped away).
@export var curtain_end_progress: float = 1.0

@export_group("Core HP Vignette")
## CRT vignette strength at full core HP.
@export var vignette_at_full_hp: float = 0.6
## CRT vignette strength when the core is at 0 HP.
@export var vignette_at_zero_hp: float = 1.8

@onready var _curtain: ColorRect = get_node_or_null("UI/Curtain") as ColorRect
@onready var _menu: Control = get_node_or_null("UI/Control/Menu") as Control
@onready var _anim: AnimationPlayer = get_node_or_null("UI/Control/AnimationPlayer") as AnimationPlayer
@onready var _crt_rect: ColorRect = get_node_or_null("Shaders/ColorRect") as ColorRect

var _wave_handler: WaveHandler = null
var _can_start: bool = false
var _main_core: Core = null
var _crt_material: ShaderMaterial = null


# Callers: Godot Engine (on node ready).
# Behavior & Mutations: Holds the prep countdown, wires the menu and the core HP vignette, then plays the curtain wipe.
func _ready() -> void:
	_wave_handler = get_tree().get_first_node_in_group("wave_handler") as WaveHandler
	if _wave_handler:
		_wave_handler.pause_prep()
	if _menu:
		_menu.gui_input.connect(_on_menu_gui_input)
	_setup_core_vignette()
	await get_tree().create_timer(curtain_start_delay).timeout
	_play_curtain_transition()


# Callers: Godot Engine (when node exits scene tree).
# Behavior & Mutations: Disconnects the main core health listener.
func _exit_tree() -> void:
	if _main_core and is_instance_valid(_main_core) and _main_core.health:
		if _main_core.health.changed.is_connected(_on_core_health_changed):
			_main_core.health.changed.disconnect(_on_core_health_changed)


# Callers: WorldManager._ready (scenes/world/_world_manager.gd).
# Behavior & Mutations: Binds the CRT material to the main core's health so the vignette grows as HP drops.
func _setup_core_vignette() -> void:
	if _crt_rect == null:
		return
	_crt_material = _crt_rect.material as ShaderMaterial
	if _crt_material == null:
		return
	_main_core = get_tree().get_first_node_in_group("main_core") as Core
	if _main_core == null or _main_core.health == null:
		return
	if not _main_core.health.changed.is_connected(_on_core_health_changed):
		_main_core.health.changed.connect(_on_core_health_changed)
	_on_core_health_changed(_main_core.health.hp, _main_core.health.max_hp)


# Callers: Health.changed of the main core (core/terminal/health.gd).
# Behavior & Mutations: Sets the CRT vignette between full-HP and zero-HP strength based on the HP ratio.
func _on_core_health_changed(current: float, maximum: float) -> void:
	if _crt_material == null or maximum <= 0.0:
		return
	var lost_ratio := clampf(1.0 - current / maximum, 0.0, 1.0)
	_crt_material.set_shader_parameter(
		"vignette_strength",
		lerpf(vignette_at_full_hp, vignette_at_zero_hp, lost_ratio)
	)


# Callers: WorldManager._ready (scenes/world/_world_manager.gd).
# Behavior & Mutations: Applies the start uniforms, tweens progress to the end value, then hides the curtain and enables the menu.
func _play_curtain_transition() -> void:
	if _curtain == null:
		_enable_menu()
		return
	var mat := _curtain.material as ShaderMaterial
	if mat == null:
		_curtain.queue_free()
		_enable_menu()
		return

	mat.set_shader_parameter("progress", curtain_start_progress)
	mat.set_shader_parameter("edge_softness", curtain_edge_softness)

	var tween := create_tween()
	tween.tween_property(mat, "shader_parameter/progress", curtain_end_progress, curtain_duration)
	tween.finished.connect(func() -> void:
		_curtain.visible = false
		_enable_menu()
	)


# Callers: Menu.gui_input (scenes/world/_world_manager.tscn).
# Behavior & Mutations: Starts the intro sequence on a left click once the curtain is gone.
func _on_menu_gui_input(event: InputEvent) -> void:
	if not _can_start:
		return
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			_on_menu_pressed()


# Callers: WorldManager._on_menu_gui_input (scenes/world/_world_manager.gd).
# Behavior & Mutations: Plays title out, then the HUD in animation, then starts the prep wave.
func _on_menu_pressed() -> void:
	_can_start = false
	AudioManager.play_sfx(&"click")

	if _anim:
		if _anim.has_animation(TITLE_OUT_ANIM):
			_anim.play(TITLE_OUT_ANIM)
			await _anim.animation_finished
		if _menu:
			_menu.visible = false
		if _anim.has_animation(UI_IN_ANIM):
			_anim.play(UI_IN_ANIM)
			await _anim.animation_finished

	_start_prep()


# Callers: WorldManager._play_curtain_transition (scenes/world/_world_manager.gd).
# Behavior & Mutations: Allows the menu to start the intro sequence once the wipe has finished.
func _enable_menu() -> void:
	_can_start = true


# Callers: WorldManager._on_menu_pressed (scenes/world/_world_manager.gd).
# Behavior & Mutations: Starts the prep countdown on the wave handler.
func _start_prep() -> void:
	if _wave_handler and is_instance_valid(_wave_handler):
		_wave_handler.start_prep()
