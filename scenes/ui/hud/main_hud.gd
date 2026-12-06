class_name MainHUD
extends Control
## Thin HUD orchestrator displaying wave/currency/core state and routing Start Wave, Shop, and Restart actions.

@export var wave_handler: WaveHandler
@export var currency: CurrencyComponent
@export var spawner: SpawnerHandler
@export var shop_ui: ShopUI
@export var upgrade_inventory_sidebar: UpgradeInventorySidebar
@export var main_core: Core

@export_group("External Widgets")
## Optional HP bar (e.g. the one in main_area) fed with the main core's health.
@export var core_hp_bar: TextureProgressBar
## Optional wave label mirrored from the wave handler.
@export var wave_counter: Label
## Optional phase label mirrored from the wave handler.
@export var phase_name: Label
## Optional currency label mirrored from the currency component.
@export var currency_counter: Label
## Optional enemy count label mirrored from the spawner.
@export var enemy_counter: Label
## Optional phase countdown label mirrored from the wave handler.
@export var phase_timer: Label
## Optional button that toggles the upgrade inventory sidebar.
@export var upgrade_inventory_toggle: Button

@export_group("Death Sequence")
## Seconds the death effect takes before the game over message appears.
@export var death_effect_duration: float = 1.5
## Target pitch multiplier for the music during the death effect.
@export var death_music_pitch: float = 0.6

@export_group("Visibility")
## Hides the built-in top bar (when an external HUD replaces it) while keeping the rest of the HUD active.
@export var hide_top_bar: bool = false

@onready var top_bar: PanelContainer = $TopBar
@onready var wave_label: Label = $TopBar/HBox/WaveLabel
@onready var phase_label: Label = $TopBar/HBox/PhaseLabel
@onready var enemies_label: Label = $TopBar/HBox/EnemiesLabel
@onready var core_hp_label: Label = $TopBar/HBox/CoreHPLabel
@onready var balance_label: Label = $TopBar/HBox/BalanceLabel
@onready var start_wave_button: Button = $TopBar/HBox/StartWaveButton
@onready var shop_button: Button = $TopBar/HBox/ShopButton
@onready var upgrade_inventory_button: Button = $TopBar/HBox/UpgradeInventoryButton
@onready var game_over_panel: PanelContainer = $Overlay/GameOverPanel
@onready var game_over_wave_label: Label = $Overlay/GameOverPanel/Margin/VBox/WaveReachedLabel
@onready var restart_button: Button = $Overlay/GameOverPanel/Margin/VBox/RestartButton

## True after the main core died; locks HUD state changes until the scene restarts.
var _game_over: bool = false


func _ready() -> void:
	top_bar.visible = not hide_top_bar
	game_over_panel.visible = false
	# Keep the Game Over panel (and its Restart button) usable while the tree is paused.
	game_over_panel.process_mode = Node.PROCESS_MODE_ALWAYS
	start_wave_button.pressed.connect(_on_start_wave_pressed)
	shop_button.pressed.connect(_on_shop_pressed)
	if upgrade_inventory_button and upgrade_inventory_sidebar:
		upgrade_inventory_button.pressed.connect(upgrade_inventory_sidebar.toggle_sidebar)
	if upgrade_inventory_toggle and upgrade_inventory_sidebar:
		upgrade_inventory_toggle.pressed.connect(upgrade_inventory_sidebar.toggle_sidebar)
	restart_button.pressed.connect(_on_restart_pressed)
	top_bar.resized.connect(_align_sidebar_below_top_bar)
	_align_sidebar_below_top_bar.call_deferred()

	SignalBus.wave_started.connect(_on_wave_started)
	SignalBus.wave_ended.connect(_on_wave_ended)
	SignalBus.wave_state_changed.connect(_on_wave_state_changed)
	SignalBus.shop_closed.connect(_on_shop_closed)
	SignalBus.shop_item_purchased.connect(_on_shop_item_purchased)
	SignalBus.core_died.connect(_on_core_died)
	SignalBus.balance_changed.connect(_on_balance_changed)

	if spawner:
		spawner.enemy_count_changed.connect(_on_enemy_count_changed)
	if main_core and main_core.health:
		main_core.health.changed.connect(_on_core_hp_changed)
		_on_core_hp_changed(main_core.health.hp, main_core.health.max_hp)

	_refresh_state()
	_refresh_balance()


func _exit_tree() -> void:
	if SignalBus.wave_started.is_connected(_on_wave_started):
		SignalBus.wave_started.disconnect(_on_wave_started)
	if SignalBus.wave_ended.is_connected(_on_wave_ended):
		SignalBus.wave_ended.disconnect(_on_wave_ended)
	if SignalBus.wave_state_changed.is_connected(_on_wave_state_changed):
		SignalBus.wave_state_changed.disconnect(_on_wave_state_changed)
	if SignalBus.shop_closed.is_connected(_on_shop_closed):
		SignalBus.shop_closed.disconnect(_on_shop_closed)
	if SignalBus.shop_item_purchased.is_connected(_on_shop_item_purchased):
		SignalBus.shop_item_purchased.disconnect(_on_shop_item_purchased)
	if SignalBus.core_died.is_connected(_on_core_died):
		SignalBus.core_died.disconnect(_on_core_died)
	if SignalBus.balance_changed.is_connected(_on_balance_changed):
		SignalBus.balance_changed.disconnect(_on_balance_changed)


## Caller: Godot Engine (every frame).
## Mutates: phase_timer text ("m:ss") and visibility from the wave handler countdown.
func _process(_delta: float) -> void:
	if phase_timer == null or wave_handler == null:
		return
	var seconds := maxi(ceili(wave_handler.get_countdown()), 0)
	phase_timer.text = "%d:%02d" % [floori(seconds / 60.0), seconds % 60]
	phase_timer.visible = wave_handler.state != WaveHandler.State.BATTLE


## Caller: top_bar.resized, or _ready() (deferred, after layout settles).
## Mutates: upgrade_inventory_sidebar.offset_top (sidebar starts at the top bar's bottom edge).
func _align_sidebar_below_top_bar() -> void:
	if upgrade_inventory_sidebar:
		upgrade_inventory_sidebar.offset_top = top_bar.size.y


func _on_start_wave_pressed() -> void:
	if wave_handler:
		wave_handler.start_wave()


func _on_shop_pressed() -> void:
	if shop_ui == null:
		return
	if shop_ui.visible:
		shop_ui.close_shop()
	else:
		shop_ui.open_shop()


func _on_restart_pressed() -> void:
	# Unpause before reloading, otherwise the new scene starts paused.
	get_tree().paused = false
	# Undo the death sequence's pitch slowdown so the next run's music is normal.
	var music := AudioManager.get_active_music_player()
	if music != null:
		music.pitch_scale = 1.0
	get_tree().reload_current_scene()


func _on_wave_started(wave: int) -> void:
	wave_label.text = "Wave: %d" % wave
	_refresh_state()


func _on_wave_ended(_wave: int) -> void:
	if _game_over:
		return
	if shop_ui and not shop_ui.visible:
		shop_ui.open_shop()


func _on_wave_state_changed(_state: int) -> void:
	_refresh_state()


func _on_shop_closed() -> void:
	if wave_handler and wave_handler.state == WaveHandler.State.SHOP:
		wave_handler.end_shop()
	_refresh_state()


func _on_shop_item_purchased(_purchasable: PurchasableResource) -> void:
	pass


func _on_enemy_count_changed(alive: int, pending: int) -> void:
	enemies_label.text = "Enemies: %d" % (alive + pending)
	if enemy_counter:
		enemy_counter.text = "%d" % (alive + pending)


func _on_core_hp_changed(current: float, maximum: float) -> void:
	core_hp_label.text = "Core HP: %d/%d" % [int(current), int(maximum)]
	if core_hp_bar:
		core_hp_bar.max_value = maximum
		core_hp_bar.value = current


func _on_core_died(is_main: bool, _max_health: int) -> void:
	if not is_main or _game_over:
		return
	_game_over = true
	start_wave_button.disabled = true
	shop_button.disabled = true
	SignalBus.game_paused.emit()
	# Freeze turrets, enemies, projectiles, spawning, waves and the terminal in one place.
	get_tree().paused = true
	_play_death_sequence()


# Caller: MainHUD._on_core_died (main_hud.gd).
# Mutates: music pitch/volume and the death melt shader progress; reveals the game over panel when done.
func _play_death_sequence() -> void:
	var reached := wave_handler.wave if wave_handler else 0
	game_over_wave_label.text = "Wave Reached: %d" % reached

	# The panel is PROCESS_MODE_ALWAYS, so this tween keeps running while the tree is paused.
	var tween := game_over_panel.create_tween().set_parallel(true)

	var music := AudioManager.get_active_music_player()
	if music != null:
		tween.tween_property(music, "pitch_scale", maxf(music.pitch_scale * death_music_pitch, 0.05), death_effect_duration)
		tween.tween_property(music, "volume_db", -80.0, death_effect_duration)

	var melt := get_tree().get_first_node_in_group("death_overlay") as ColorRect
	if melt != null:
		melt.visible = true
		var mat := melt.material as ShaderMaterial
		if mat != null:
			tween.tween_property(mat, "shader_parameter/progress", 0.0, death_effect_duration)

	tween.chain().tween_callback(func() -> void: game_over_panel.visible = true)


func _refresh_state() -> void:
	if wave_handler == null or _game_over:
		return
	var state_name: String = WaveHandler.State.keys()[wave_handler.state]
	wave_label.text = "Wave: %d" % wave_handler.wave
	phase_label.text = "Phase: %s" % state_name
	if wave_counter:
		wave_counter.text = "WAVE %d" % wave_handler.wave
	if phase_name:
		phase_name.text = "%s PHASE" % state_name
	start_wave_button.disabled = wave_handler.state != WaveHandler.State.PREP
	shop_button.disabled = wave_handler.state == WaveHandler.State.BATTLE
	if wave_handler.state != WaveHandler.State.BATTLE:
		enemies_label.text = "Enemies: 0"
		if enemy_counter:
			enemy_counter.text = "0"


## Caller: SignalBus.balance_changed (emitted by currency_component.gd).
## Mutates: balance_label.text and the optional currency_counter text.
func _on_balance_changed(balance: float) -> void:
	balance_label.text = "$%.0f" % balance
	if currency_counter:
		currency_counter.text = "%d" % int(balance)


func _refresh_balance() -> void:
	if currency:
		_on_balance_changed(currency.balance)
