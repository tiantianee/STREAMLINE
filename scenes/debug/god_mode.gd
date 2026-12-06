extends Node
## God Mode sandbox: place any tile, spawn any enemy and grant any upgrade.
## Runs as its own scene that instances main_area, so no existing scene is modified.
##
## Controls: click a palette entry, then left click in the world to place it.
## Right click / Escape cancels. F1 hides or shows the UI (Minecraft style).
## Typing P, V, I (P = V x I) also toggles the UI.

const TERMINAL_SCENE: PackedScene = preload("res://scenes/player/terminal.tscn")
const WIRE_SCENE: PackedScene = preload("res://scenes/player/wire.tscn")
const LEVER_SCENE: PackedScene = preload("res://scenes/player/lever.tscn")
const TURRET_SCENE: PackedScene = preload("res://scenes/plugins_turrets/basic_turret.tscn")
const SHIELD_SCENE: PackedScene = preload("res://scenes/plugins_turrets/shield_plugin.tscn")
const MINI_CORE_SCENE: PackedScene = preload("res://scenes/player/mini_core.tscn")
const CORE_SCENE: PackedScene = preload("res://scenes/player/core.tscn")

const TERMINAL_DATA_DIR := "res://data/terminals"
const ENEMY_SCENE_DIR := "res://scenes/enemy"
const UPGRADE_DATA_DIR := "res://data/upgrades"

## Canvas layer of the god panel; above the normal HUD.
const GOD_UI_LAYER := 110

## Cheat code that toggles the god UI: type P, V, I (P = V x I).
const GOD_SEQUENCE: Array[int] = [KEY_P, KEY_V, KEY_I]
## Seconds allowed between cheat keys before the sequence resets.
const GOD_SEQUENCE_TIMEOUT: float = 1.0

@onready var _main_area: Node = $MainArea

var _entity_container: Node2D = null
var _wave_handler: WaveHandler = null
var _upgrade_inventory: UpgradeInventory = null
var _currency: CurrencyComponent = null
var _main_core: Core = null
var _hud_root: Control = null

var _tiles: Array[Dictionary] = []
var _enemies: Array[Dictionary] = []
var _upgrades: Array[Dictionary] = []

## Selected palette entry. Left click places it, right click / Escape cancels.
var _pending: Dictionary = {}
## Everything spawned by god mode, used by the "Clear God Spawns" button.
var _spawned: Array[Node] = []

var _panel: PanelContainer = null
var _status_label: Label = null
## True while F1 is hiding the UI.
var _ui_hidden: bool = false
## Progress through GOD_SEQUENCE; 0 = waiting for the first key.
var _seq_index: int = 0
## Time left before an unfinished GOD_SEQUENCE resets.
var _seq_timer: float = 0.0
## Immunity toggles applied to every Core / turret.
var _core_invincible: bool = false
var _turrets_invincible: bool = false


# Callers: Godot Engine (on node ready).
# Behavior & Mutations: Resolves the world systems, builds the palettes and panel, frees the camera and freezes the prep timer.
func _ready() -> void:
	_resolve_refs()
	_build_catalogs()
	_build_ui()
	_free_camera()
	if _wave_handler:
		_wave_handler.pause_prep()


# Callers: GodMode._ready (scenes/debug/god_mode.gd).
# Behavior & Mutations: Caches the main_area systems used by the panel; no other mutations.
func _resolve_refs() -> void:
	if _main_area == null:
		push_error("GodMode: MainArea child is missing.")
		return
	_entity_container = _main_area.get_node_or_null("EntityContainer") as Node2D
	_wave_handler = _main_area.get_node_or_null("Managers/WaveHandler") as WaveHandler
	_upgrade_inventory = _main_area.get_node_or_null("Managers/UpgradeInventory") as UpgradeInventory
	_currency = _main_area.get_node_or_null("Managers/CurrencyComponent") as CurrencyComponent
	_main_core = get_tree().get_first_node_in_group("main_core") as Core
	_hud_root = _main_area.get_node_or_null("HUD/Main") as Control


# Callers: GodMode._ready.
# Behavior & Mutations: Removes the camera limits and lowers the zoom floor so the view can roam and zoom out freely.
func _free_camera() -> void:
	var cam := _main_area.get_node_or_null("ObjectContainer/FreeCam") as FreeCam
	if cam == null:
		return
	# Godot's default sentinel limits; FreeCam treats these as "no limits".
	cam.limit_left = -10000000
	cam.limit_top = -10000000
	cam.limit_right = 10000000
	cam.limit_bottom = 10000000
	cam.min_zoom = 0.1


# ---------------------------------------------------------------------------
# Catalogs
# ---------------------------------------------------------------------------

# Callers: GodMode._ready.
# Behavior & Mutations: Fills _tiles, _enemies and _upgrades from the existing data/scene folders.
func _build_catalogs() -> void:
	_tiles = _build_tile_catalog()
	_enemies = _scan_enemies()
	_upgrades = _scan_upgrades()


# Callers: GodMode._build_catalogs.
# Behavior & Mutations: Returns every terminal data plus the fixed tile scenes; no state mutations.
func _build_tile_catalog() -> Array[Dictionary]:
	var entries: Array[Dictionary] = []
	var dir := DirAccess.open(TERMINAL_DATA_DIR)
	if dir != null:
		for file in dir.get_files():
			if not file.ends_with(".tres"):
				continue
			var data := load(TERMINAL_DATA_DIR + "/" + file) as TerminalData
			if data != null:
				entries.append({
					"label": "Terminal: %s" % String(data.id),
					"kind": "tile",
					"scene": TERMINAL_SCENE,
					"terminal_data": data,
				})
	entries.append({"label": "Wire", "kind": "tile", "scene": WIRE_SCENE})
	entries.append({"label": "Lever", "kind": "tile", "scene": LEVER_SCENE})
	entries.append({"label": "Turret", "kind": "tile", "scene": TURRET_SCENE})
	entries.append({"label": "Shield", "kind": "tile", "scene": SHIELD_SCENE})
	entries.append({"label": "Mini Core", "kind": "tile", "scene": MINI_CORE_SCENE})
	entries.append({"label": "Core (main)", "kind": "tile", "scene": CORE_SCENE})
	return entries


# Callers: GodMode._build_catalogs.
# Behavior & Mutations: Probes every scene in scenes/enemy and keeps the ones whose root is an Enemy.
func _scan_enemies() -> Array[Dictionary]:
	var entries: Array[Dictionary] = []
	var dir := DirAccess.open(ENEMY_SCENE_DIR)
	if dir == null:
		return entries
	for file in dir.get_files():
		if not file.ends_with(".tscn"):
			continue
		var scene := load(ENEMY_SCENE_DIR + "/" + file) as PackedScene
		if scene == null:
			continue
		var probe := scene.instantiate()
		if probe == null:
			continue
		var is_enemy := probe is Enemy
		probe.free()
		if is_enemy:
			entries.append({
				"label": _pretty_name(file.get_basename()),
				"kind": "enemy",
				"scene": scene,
			})
	entries.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["label"] < b["label"])
	return entries


# Callers: GodMode._build_catalogs.
# Behavior & Mutations: Recursively loads every PluginUpgradeResource under data/upgrades.
func _scan_upgrades() -> Array[Dictionary]:
	var entries: Array[Dictionary] = []
	_scan_upgrade_dir(UPGRADE_DATA_DIR, entries)
	entries.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["label"] < b["label"])
	return entries


# Callers: GodMode._scan_upgrades (recursive).
# Behavior & Mutations: Appends upgrades found in path and its subfolders to entries.
func _scan_upgrade_dir(path: String, entries: Array[Dictionary]) -> void:
	var dir := DirAccess.open(path)
	if dir == null:
		return
	for file in dir.get_files():
		if not file.ends_with(".tres"):
			continue
		var res := load(path + "/" + file)
		if res is PluginUpgradeResource:
			var upgrade := res as PluginUpgradeResource
			var label := upgrade.display_name if upgrade.display_name != "" else file.get_basename()
			var kind := "Turret"
			if upgrade is ShieldUpgradeResource:
				kind = "Shield"
			elif upgrade is SlotUpgradeResource:
				kind = "EX"
			entries.append({"label": "%s [%s]" % [label, kind], "kind": "upgrade", "upgrade": upgrade})
	for sub in dir.get_directories():
		_scan_upgrade_dir(path + "/" + sub, entries)


# Callers: GodMode._scan_enemies.
# Behavior & Mutations: Turns "enemy_zero_day" into "Zero Day"; no state mutations.
func _pretty_name(raw: String) -> String:
	return raw.replace("enemy_", "").replace("_", " ").capitalize()


# ---------------------------------------------------------------------------
# God panel
# ---------------------------------------------------------------------------

# Callers: GodMode._ready.
# Behavior & Mutations: Builds the god panel (Tiles / Enemies / Upgrades / World tabs) in code.
func _build_ui() -> void:
	var layer := CanvasLayer.new()
	layer.name = "GodLayer"
	layer.layer = GOD_UI_LAYER
	add_child(layer)

	_panel = PanelContainer.new()
	_panel.name = "GodPanel"
	_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_panel.anchor_left = 1.0
	_panel.anchor_right = 1.0
	_panel.anchor_top = 0.0
	_panel.anchor_bottom = 1.0
	_panel.offset_left = -372.0
	_panel.offset_right = -16.0
	_panel.offset_top = 16.0
	_panel.offset_bottom = -16.0
	layer.add_child(_panel)

	var margin := MarginContainer.new()
	for side in ["left", "top", "right", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 8)
	_panel.add_child(margin)

	var vbox := VBoxContainer.new()
	margin.add_child(vbox)

	var title := Label.new()
	title.text = "GOD MODE  -  F1 to hide"
	vbox.add_child(title)

	_status_label = Label.new()
	_status_label.text = "Pick a tile, enemy or upgrade."
	_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status_label.custom_minimum_size = Vector2(0.0, 36.0)
	vbox.add_child(_status_label)

	var cancel_button := Button.new()
	cancel_button.text = "Cancel Placement"
	cancel_button.pressed.connect(_cancel_pending)
	vbox.add_child(cancel_button)

	var tabs := TabContainer.new()
	tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vbox.add_child(tabs)
	tabs.add_child(_make_entry_tab("Tiles", _tiles, _on_palette_selected))
	tabs.add_child(_make_entry_tab("Enemies", _enemies, _on_palette_selected))
	tabs.add_child(_make_entry_tab("Upgrades", _upgrades, _on_upgrade_selected))
	tabs.add_child(_make_world_tab())


# Callers: GodMode._build_ui.
# Behavior and Mutations: Returns a scrollable tab of buttons, one per entry, wiring each to on_selected.
func _make_entry_tab(tab_name: String, entries: Array[Dictionary], on_selected: Callable) -> Control:
	var scroll := ScrollContainer.new()
	scroll.name = tab_name
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED

	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(list)

	for entry in entries:
		var button := Button.new()
		button.text = entry["label"]
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.pressed.connect(on_selected.bind(entry))
		list.add_child(button)
	return scroll


# Callers: GodMode._build_ui.
# Behavior & Mutations: Returns the "World" tab with currency, core, enemy and spawn utilities.
func _make_world_tab() -> Control:
	var scroll := ScrollContainer.new()
	scroll.name = "World"
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED

	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(list)

	_add_action_button(list, "Money +1000", func() -> void:
		if _currency:
			_currency.add_balance(1000.0)
	)
	_add_action_button(list, "Heal Main Core", _heal_core)
	_add_action_button(list, "Kill All Enemies", _kill_all_enemies)
	_add_action_button(list, "Clear God Spawns", _clear_spawned)
	_add_action_button(list, "Start Wave", _start_wave)
	_add_action_button(list, "End Wave", _end_wave)

	var invincible_check := CheckButton.new()
	invincible_check.text = "Cores Invincible"
	invincible_check.toggled.connect(_set_core_invincible)
	list.add_child(invincible_check)

	var turret_invincible_check := CheckButton.new()
	turret_invincible_check.text = "Turrets Invincible"
	turret_invincible_check.toggled.connect(_set_turrets_invincible)
	list.add_child(turret_invincible_check)

	var prep_check := CheckButton.new()
	prep_check.text = "Prep Timer Running"
	prep_check.button_pressed = false
	prep_check.toggled.connect(_set_prep_running)
	list.add_child(prep_check)
	return scroll


# Callers: GodMode._make_world_tab.
# Behavior & Mutations: Adds a full-width button running action to parent.
func _add_action_button(parent: Control, label: String, action: Callable) -> void:
	var button := Button.new()
	button.text = label
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.pressed.connect(action)
	parent.add_child(button)


# ---------------------------------------------------------------------------
# Palette selection & placement
# ---------------------------------------------------------------------------

# Callers: palette buttons in the Tiles / Enemies tabs.
# Behavior & Mutations: Selects entry for placement (or cancels it when pressed again) and updates the status label.
func _on_palette_selected(entry: Dictionary) -> void:
	if not _pending.is_empty() and _pending["label"] == entry["label"]:
		_cancel_pending()
		return
	_pending = entry
	_status_label.text = "Placing %s - left click to place, right click to cancel." % entry["label"]


# Callers: palette buttons in the Upgrades tab.
# Behavior & Mutations: Adds the chosen upgrade to the UpgradeInventory so the normal UpgradePanel can equip it.
func _on_upgrade_selected(entry: Dictionary) -> void:
	if _upgrade_inventory == null:
		_status_label.text = "No UpgradeInventory found."
		return
	var upgrade := entry["upgrade"] as PluginUpgradeResource
	if upgrade == null:
		return
	_upgrade_inventory.add_upgrade(upgrade)
	_status_label.text = "Added %s to the upgrade inventory." % entry["label"]


# Callers: GodMode._unhandled_input (left click while placing).
# Behavior & Mutations: Spawns the pending entry at the mouse world position; keeps it selected for repeated placement.
func _place_pending() -> void:
	if _pending.is_empty() or _entity_container == null:
		return
	var world_pos := _entity_container.get_global_mouse_position()
	match String(_pending.get("kind", "")):
		"enemy":
			_spawn_enemy(_pending["scene"] as PackedScene, world_pos)
		"tile":
			_spawn_tile(_pending, world_pos)


# Callers: GodMode._place_pending.
# Behavior & Mutations: Instantiates a tile under EntityContainer, snaps it to the grid, runs Terminal.setup() when needed, and tracks it.
func _spawn_tile(entry: Dictionary, world_pos: Vector2) -> Node2D:
	var scene := entry["scene"] as PackedScene
	if scene == null:
		return null
	var entity := scene.instantiate() as Node2D
	if entity == null:
		return null
	_entity_container.add_child(entity)
	entity.global_position = world_pos

	var terminal_data := entry.get("terminal_data") as TerminalData
	if terminal_data != null and entity.has_method("setup"):
		entity.call("setup", terminal_data, randi() | 1)

	_apply_invincibility()
	_spawned.append(entity)
	return entity


# Callers: GodMode._place_pending.
# Behavior & Mutations: Instantiates an enemy under EntityContainer at world_pos, applies wave scaling and targets the main core; tracks it.
func _spawn_enemy(scene: PackedScene, world_pos: Vector2) -> void:
	if scene == null:
		return
	var enemy := scene.instantiate() as Enemy
	if enemy == null:
		return
	_entity_container.add_child(enemy)
	enemy.global_position = world_pos
	if _wave_handler:
		enemy.apply_wave_scaling(_wave_handler.wave)
	var core_target := _get_core_target()
	if core_target:
		enemy.set_primary_target(core_target)
	_spawned.append(enemy)


# Callers: GodMode._unhandled_input (right click / Escape).
# Behavior & Mutations: Clears the pending placement and updates the status label.
func _cancel_pending() -> void:
	if _pending.is_empty():
		return
	_pending = {}
	_status_label.text = "Placement cancelled."


# Callers: F1 / P-V-I in GodMode._unhandled_input.
# Behavior & Mutations: Hides/shows the game HUD, the god panel and the in-world overlays together, Minecraft-style.
func _toggle_ui() -> void:
	_ui_hidden = not _ui_hidden
	if _hud_root:
		_hud_root.visible = not _ui_hidden
	if _panel:
		_panel.visible = not _ui_hidden
	_apply_overlay_visibility()


# Callers: GodMode._unhandled_input.
# Behavior & Mutations: Advances the P-V-I cheat sequence; toggles the UI and returns true when it completes.
func _feed_god_sequence(key: InputEventKey) -> bool:
	var pressed_key: int = key.physical_keycode if key.physical_keycode != 0 else key.keycode
	if pressed_key != GOD_SEQUENCE[_seq_index]:
		# A mismatched key restarts the sequence when it is the first key.
		_seq_index = 1 if pressed_key == GOD_SEQUENCE[0] else 0
		_seq_timer = GOD_SEQUENCE_TIMEOUT if _seq_index > 0 else 0.0
		return false
	_seq_index += 1
	_seq_timer = GOD_SEQUENCE_TIMEOUT
	if _seq_index < GOD_SEQUENCE.size():
		return false
	_seq_index = 0
	_toggle_ui()
	return true


# Callers: Godot Engine (every frame).
# Behavior & Mutations: Expires an unfinished cheat sequence; while the UI is hidden, keeps in-world overlays invisible even when their scripts refresh them.
func _process(delta: float) -> void:
	if _seq_index > 0:
		_seq_timer -= delta
		if _seq_timer <= 0.0:
			_seq_index = 0
	if _ui_hidden:
		_apply_overlay_visibility()


# Callers: GodMode._toggle_ui and GodMode._process.
# Behavior & Mutations: Sets alpha of every in-world health bar and unpowered energy icon to 0 while hidden, 1 when shown.
func _apply_overlay_visibility() -> void:
	if _entity_container == null:
		return
	var alpha := 0.0 if _ui_hidden else 1.0
	for overlay in _collect_overlays(_entity_container):
		if is_instance_valid(overlay):
			overlay.self_modulate.a = alpha


# Callers: GodMode._apply_overlay_visibility.
# Behavior & Mutations: Returns every HealthIndicator and unpowered energy icon under root; no state mutations.
func _collect_overlays(root: Node) -> Array[CanvasItem]:
	var overlays: Array[CanvasItem] = []
	for child in root.get_children():
		if child is HealthIndicator:
			overlays.append(child as CanvasItem)
		elif child.name == "_UnpoweredIndicator":
			var icon := child.get_node_or_null("Icon") as CanvasItem
			if icon:
				overlays.append(icon)
		if child.get_child_count() > 0:
			overlays.append_array(_collect_overlays(child))
	return overlays


# Callers: Godot Engine (input not consumed by the HUD or the world).
# Behavior & Mutations: P-V-I or F1 toggles the panel, Escape cancels placement, and clicks place the pending entry.
func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey:
		var key := event as InputEventKey
		if key.pressed and not key.echo:
			if _feed_god_sequence(key):
				get_viewport().set_input_as_handled()
				return
			if key.keycode == KEY_F1:
				_toggle_ui()
				get_viewport().set_input_as_handled()
				return
			if key.keycode == KEY_ESCAPE and not _pending.is_empty():
				_cancel_pending()
				return

	if _pending.is_empty():
		return
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if not mb.pressed:
			return
		if mb.button_index == MOUSE_BUTTON_RIGHT:
			_cancel_pending()
			get_viewport().set_input_as_handled()
		elif mb.button_index == MOUSE_BUTTON_LEFT:
			_place_pending()
			get_viewport().set_input_as_handled()


# ---------------------------------------------------------------------------
# World tools
# ---------------------------------------------------------------------------

# Callers: "Heal Main Core" button.
# Behavior & Mutations: Refills the main core's health.
func _heal_core() -> void:
	if _main_core and _main_core.health:
		_main_core.health.heal(_main_core.health.max_hp)
		_status_label.text = "Main core healed."


# Callers: "Kill All Enemies" button.
# Behavior & Mutations: Applies lethal damage to every Enemy under EntityContainer so normal death logic runs.
func _kill_all_enemies() -> void:
	if _entity_container == null:
		return
	var killed := 0
	for child in _entity_container.get_children():
		if child is Enemy and is_instance_valid(child):
			var enemy := child as Enemy
			if enemy.health:
				enemy.health.apply_damage(999999)
				killed += 1
	_status_label.text = "Killed %d enemies." % killed


# Callers: "Clear God Spawns" button.
# Behavior & Mutations: Frees every node spawned by god mode and empties the tracking list.
func _clear_spawned() -> void:
	var cleared := 0
	for node in _spawned:
		if is_instance_valid(node):
			node.queue_free()
			cleared += 1
	_spawned.clear()
	_status_label.text = "Cleared %d god spawns." % cleared


# Callers: "Cores Invincible" check button.
# Behavior & Mutations: Stores the toggle and enables/disables every Core hurtbox.
func _set_core_invincible(enabled: bool) -> void:
	_core_invincible = enabled
	_apply_invincibility()
	_status_label.text = "Cores invincible." if enabled else "Cores vulnerable."


# Callers: "Turrets Invincible" check button.
# Behavior & Mutations: Stores the toggle and enables/disables every turret/shield hurtbox.
func _set_turrets_invincible(enabled: bool) -> void:
	_turrets_invincible = enabled
	_apply_invincibility()
	_status_label.text = "Turrets invincible." if enabled else "Turrets vulnerable."


# Callers: the two immunity toggles and GodMode._spawn_tile.
# Behavior & Mutations: Sets hurtbox.active on every Core and Plugins under EntityContainer from the toggles.
func _apply_invincibility() -> void:
	if _entity_container == null:
		return
	for node in _collect_entities(_entity_container):
		if node is Core:
			var core := node as Core
			if core.hurtbox:
				core.hurtbox.set_active(not _core_invincible)
		elif node is Plugins:
			var plugin := node as Plugins
			if plugin.hurtbox:
				plugin.hurtbox.set_active(not _turrets_invincible)


# Callers: GodMode._apply_invincibility.
# Behavior & Mutations: Returns every Core and Plugins node under root (recursive); no state mutations.
func _collect_entities(root: Node) -> Array[Node]:
	var entities: Array[Node] = []
	for child in root.get_children():
		if child is Core or child is Plugins:
			entities.append(child)
		if child.get_child_count() > 0:
			entities.append_array(_collect_entities(child))
	return entities


# Callers: "Prep Timer Running" check button.
# Behavior & Mutations: Pauses or restarts the prep countdown on the wave handler.
func _set_prep_running(enabled: bool) -> void:
	if _wave_handler == null:
		return
	if enabled:
		_wave_handler.start_prep()
	else:
		_wave_handler.pause_prep()


# Callers: "Start Wave" button.
# Behavior & Mutations: Starts the battle phase immediately when the wave handler is in prep.
func _start_wave() -> void:
	if _wave_handler:
		_wave_handler.start_wave()


# Callers: "End Wave" button.
# Behavior & Mutations: Ends the battle phase and moves the wave handler to the shop phase.
func _end_wave() -> void:
	if _wave_handler:
		_wave_handler.end_wave()


# Callers: GodMode._spawn_enemy.
# Behavior & Mutations: Returns the main core's TargetableComponent, refreshing the cached core when it was freed.
func _get_core_target() -> TargetableComponent:
	if _main_core == null or not is_instance_valid(_main_core):
		_main_core = get_tree().get_first_node_in_group("main_core") as Core
	if _main_core == null:
		return null
	return _main_core.get_node_or_null("TargetableComponent") as TargetableComponent
