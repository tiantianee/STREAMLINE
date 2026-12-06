extends Node
## Plays the intro (diagonal curtain wipe, then title out + HUD in on menu click)
## and starts the prep wave once the HUD animation has finished.

## Library key of the intro title fade-out animation.
const TITLE_OUT_ANIM := &"title_out"
## Library key of the animation that slides the HUD in.
const UI_IN_ANIM := &"UI_in"
## Shader that melts the death viewport away.
const DEATH_MELT_SHADER: Shader = preload("res://resources/shaders/death_melt.gdshader")
## CanvasLayer used by the death melt; above every other layer.
const DEATH_OVERLAY_LAYER := 100
## Cheat code that opens the God Mode sandbox: type P, V, I (P = V x I).
const GOD_SEQUENCE: Array[int] = [KEY_P, KEY_V, KEY_I]
## Seconds allowed between cheat keys before the sequence resets.
const GOD_SEQUENCE_TIMEOUT: float = 1.0
## Sandbox scene the cheat code switches to.
const GOD_MODE_SCENE := "res://scenes/debug/god_mode.tscn"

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

@export_group("Death Sequence")
## Seconds after the pixel melt begins before fading the screen to black.
@export var death_fade_delay: float = 0.8
## Seconds the fade-to-black overlay takes once death_fade_delay elapses.
@export var death_fade_duration: float = 1.0

@onready var _curtain: ColorRect = get_node_or_null("UI/Curtain") as ColorRect
@onready var _menu: Control = get_node_or_null("UI/Control/Menu") as Control
@onready var _anim: AnimationPlayer = get_node_or_null("UI/Control/AnimationPlayer") as AnimationPlayer
@onready var _crt_rect: ColorRect = get_node_or_null("Shaders/ColorRect") as ColorRect
@onready var _hud: CanvasLayer = get_node_or_null("Stage/HUD") as CanvasLayer
@onready var _shaders: CanvasLayer = get_node_or_null("Shaders") as CanvasLayer
@onready var _ui: CanvasLayer = get_node_or_null("UI") as CanvasLayer
@onready var _death_viewport: SubViewport = get_node_or_null("DeathViewport") as SubViewport

var _wave_handler: WaveHandler = null
var _can_start: bool = false
var _main_core: Core = null
var _crt_material: ShaderMaterial = null
var _death_layer: CanvasLayer = null
var _death_snapshot: TextureRect = null
var _death_active: bool = false

## Progress through GOD_SEQUENCE; 0 = waiting for the first key.
var _seq_index: int = 0
## Time left before an unfinished GOD_SEQUENCE resets.
var _seq_timer: float = 0.0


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


# Callers: Godot Engine (every frame).
# Behavior & Mutations: Expires an unfinished cheat sequence.
func _process(delta: float) -> void:
	if _seq_index <= 0:
		return
	_seq_timer -= delta
	if _seq_timer <= 0.0:
		_seq_index = 0


# Callers: Godot Engine (unhandled key events).
# Behavior & Mutations: Detects the P-V-I cheat code in debug builds and switches to the God Mode sandbox.
func _unhandled_input(event: InputEvent) -> void:
	if not OS.is_debug_build() or _is_already_in_god_mode() or _has_text_focus():
		return
	if not (event is InputEventKey):
		return
	var key := event as InputEventKey
	if not key.pressed or key.echo:
		return
	var pressed_key: int = key.physical_keycode if key.physical_keycode != 0 else key.keycode
	if pressed_key != GOD_SEQUENCE[_seq_index]:
		# A mismatched key restarts the sequence when it is the first key.
		_seq_index = 1 if pressed_key == GOD_SEQUENCE[0] else 0
		_seq_timer = GOD_SEQUENCE_TIMEOUT if _seq_index > 0 else 0.0
		return
	_seq_index += 1
	_seq_timer = GOD_SEQUENCE_TIMEOUT
	if _seq_index < GOD_SEQUENCE.size():
		return
	_seq_index = 0
	get_viewport().set_input_as_handled()
	get_tree().change_scene_to_file(GOD_MODE_SCENE)


# Callers: WorldManager._unhandled_input.
# Behavior & Mutations: Returns true when the running scene is already the God Mode sandbox; no state mutations.
func _is_already_in_god_mode() -> bool:
	var current := get_tree().current_scene
	return current != null and current.scene_file_path.ends_with("god_mode.tscn")


# Callers: WorldManager._unhandled_input.
# Behavior & Mutations: Returns true while a text field has focus so cheat keys do not fire while typing; no state mutations.
func _has_text_focus() -> bool:
	var focus := get_viewport().gui_get_focus_owner()
	return focus is LineEdit or focus is TextEdit


# Callers: MainHUD._play_death_sequence (scenes/ui/hud/main_hud.gd) on main core death.
# Behavior & Mutations: Captures the world + HUD/UI/CRT in DeathViewport, runs the pixel melt shader (0 -> 1)
# while fading to black after death_fade_delay, resets shaders, and restores reparented layers under black.
func play_death_melt(duration: float) -> void:
	if _death_active or _death_viewport == null:
		return
	_death_active = true

	var window_size := get_viewport().get_visible_rect().size
	_death_viewport.size = Vector2i(window_size)
	# Share the live 2D world so nothing has to move out of (and back into) the scene tree.
	_death_viewport.world_2d = get_viewport().world_2d
	# Match the main camera so the viewport shows exactly what the player sees.
	_death_viewport.canvas_transform = get_viewport().canvas_transform
	_death_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS

	# CanvasLayers live in the viewport, not the shared world, so move them in so the HUD/CRT are captured too.
	var moved: Array[Node] = []
	var parents: Array[Node] = []
	for node in [_hud, _ui, _shaders]:
		if node != null:
			moved.append(node)
			parents.append(node.get_parent())
			node.reparent(_death_viewport, false)

	# Main-viewport overlay: black backdrop, melting SubViewport snapshot, and delayed fade-to-black on top.
	_death_layer = CanvasLayer.new()
	_death_layer.layer = DEATH_OVERLAY_LAYER
	add_child(_death_layer)

	var black := ColorRect.new()
	black.color = Color.BLACK
	black.mouse_filter = Control.MOUSE_FILTER_IGNORE
	black.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_death_layer.add_child(black)

	_death_snapshot = TextureRect.new()
	_death_snapshot.name = "DeathSnapshot"
	_death_snapshot.texture = _death_viewport.get_texture()
	_death_snapshot.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_death_snapshot.stretch_mode = TextureRect.STRETCH_SCALE
	_death_snapshot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_death_snapshot.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var mat := ShaderMaterial.new()
	mat.shader = DEATH_MELT_SHADER
	mat.set_shader_parameter("progress", 0.0)
	_death_snapshot.material = mat
	_death_layer.add_child(_death_snapshot)

	var fade_rect := ColorRect.new()
	fade_rect.name = "FadeToBlack"
	fade_rect.color = Color(0.0, 0.0, 0.0, 0.0)
	fade_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fade_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_death_layer.add_child(fade_rect)

	# Run pixel melt (progress 0 -> 1) and delayed fade-to-black concurrently while the SceneTree is paused.
	var melt_tween := create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	melt_tween.tween_property(mat, "shader_parameter/progress", 1.0, maxf(duration, 0.01))

	var fade_tween := create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	if death_fade_delay > 0.0:
		fade_tween.tween_interval(death_fade_delay)
	fade_tween.tween_property(fade_rect, "color:a", 1.0, maxf(death_fade_duration, 0.01))

	if melt_tween.is_running():
		await melt_tween.finished
	if fade_tween.is_running():
		await fade_tween.finished

	# Screen is solid black now: reset shaders and restore moved layers before revealing the death message.
	_reset_death_shaders(mat)
	for i in moved.size():
		var node: Node = moved[i]
		var parent: Node = parents[i]
		if is_instance_valid(node) and is_instance_valid(parent):
			node.reparent(parent, false)


# Callers: WorldManager.play_death_melt (scenes/world/_world_manager.gd).
# Behavior & Mutations: Clears the snapshot melt shader/progress and restores CRT vignette back to full-HP defaults.
func _reset_death_shaders(melt_material: ShaderMaterial) -> void:
	if melt_material != null:
		melt_material.set_shader_parameter("progress", 0.0)
	if is_instance_valid(_death_snapshot):
		_death_snapshot.material = null
		_death_snapshot.visible = false
	if _crt_material != null:
		_crt_material.set_shader_parameter("vignette_strength", vignette_at_full_hp)


# Callers: MainHUD._play_death_sequence (scenes/ui/hud/main_hud.gd) once its own black backdrop is visible.
# Behavior & Mutations: Drops the death overlay and disables the death viewport; the game over screen stays.
func finish_death_melt() -> void:
	if _death_layer != null:
		_death_layer.queue_free()
		_death_layer = null
	_death_snapshot = null
	if _death_viewport != null:
		_death_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_death_active = false
