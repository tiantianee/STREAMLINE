---
description: Session learning notes covering ShieldPlugin, Turret/Shield UpgradePanel & Range visuals, Enemy kill currency rewards, and UpgradeInventorySidebar.
---

# Session Learning Notes

## 1. Shield System (`ShieldPlugin` & `Plugins`)
- **`Plugins`** (`scenes/plugins_turrets/plugins.gd`): Base class for mountable plugins. Owns layer-6 `shield_detector` (`SHIELD_LAYER_MASK = 1 << 5`), `_shield_sources`, `_under_shield_protection`, and `take_damage()`.
- **`ShieldPlugin`** (`scenes/plugins_turrets/shield_plugin.gd`):
  - Uses `@tool` + `Engine.is_editor_hint()` guards so `range` resizes `ProtectionArea`'s `CircleShape2D` live in the Inspector.
  - `absorb_damage()` clamps absorbed damage, returns leftover damage, resets `_recharge_timer = get_interval()`, and emits `SignalBus.shield_hp_changed` / `shield_depleted`.
  - **Important**: Do **not** disable `protection_area` when depleted; `absorb_damage()` already returns full `damage` when `_current_protection <= 0.0`. Disabling `monitorable` causes `area_exited` to remove the shield from `_shield_sources`, breaking protection after recharge.
- **`ShieldIndicator`** (`scenes/ui/health/shield_indicator.gd`): Extends `HealthIndicator`, listens to `SignalBus.shield_hp_changed` filtered by `shield_plugin`, and shows `"Recharging... Xs"` while `_current_protection <= 0.0`.

## 2. UpgradePanel, Range Visuals & `UpgradeHandlerComponent`
- **`UpgradeSlot`** (`scenes/ui/upgrade/upgrade_slot.gd`): Uses `Resource` instead of `TurretUpgradeResource` so it supports both `TurretUpgradeResource` and `ShieldUpgradeResource`.
- **`UpgradePanel`** (`scenes/ui/upgrade/upgrade_panel.gd` & `.tscn`): Displays `Shield` / `Recharge` / `Range` for `ShieldPlugin` and `Damage` / `Reload Speed` / `Range` for `BasicTurret`.
- **Range Perimeter (`_draw()`)**: Both `ShieldPlugin` and `BasicTurret` listen to `SignalBus.upgrade_panel_toggled` to toggle `_is_selected` and draw their range circle/arc. `BasicTurret` also listens to `SignalBus.turret_upgrades_changed` to redraw live when upgrades change.
- **Scene Wiring**: `BasicTurret` requires `upgrade_handler = NodePath("UpgradeHandlerComponent")` in `basic_turret.tscn` so `get_range()` uses `UpgradeHandlerComponent.get_range()` instead of falling back to `_detection_circle.radius`.

## 3. Enemy Kill Currency Reward
- **`SignalBus`** (`_global/signal_bus.gd`, `#region Enemy`): Added `signal enemy_died(enemy: Node, max_health: float)`.
- **`Enemy`** (`core/enemy/enemy.gd`): Emits `SignalBus.enemy_died.emit(self, health.max_health if health else 0.0)` in `_on_died()`.
- **`CurrencyComponent`** (`core/shop_and_currency/currency_component.gd`): Connects `SignalBus.enemy_died` and awards `max_health * enemy_kill_reward_ratio` (default `0.5`).

## 4. Upgrade Inventory Sidebar UI
- **`UpgradeInventorySidebar`** (`scenes/ui/upgrade/upgrade_inventory_sidebar.gd` & `.tscn`): Displays `UpgradeInventory.available_upgrades` in `%InventoryGrid` and toggles via `toggle_sidebar()` / `%CloseButton`.
- **HUD Wiring**: `MainHUD` (`main_hud.gd` & `main_hud.tscn`) has `UpgradeInventoryButton` connected to `@export var upgrade_inventory_sidebar`, which is wired to `HUD/UpgradeInventorySidebar` in `main_area.tscn`.

## 5. Power System (components, solver & hover readout)
- **Components** (`core/components/power/`):
  - `power_component.gd`: Base class; caches the sibling `GridBody` once.
  - `power_supply_component.gd`: Voltage source (`Core` / `MiniCore`, 12 V).
  - `power_user_component.gd`: Load (`resistance`); writes `delivered_voltage/current/power`.
  - `power_passing_component.gd`: Ports (`DIR_*`), one-way `output_mask`, lever `is_open`, `node_voltage`.
  - `power_indicator_component.gd`: Unpowered icon / parent darkening.
- **Solver** (`core/terminal/PowerNetwork.gd`): General resistive circuit via nodal analysis (Gauss-Seidel). Ideal wires merge into one electrical node; the supply voltage is a fixed node; each island is solved and emits `network_recomputed` after the debounced solve. Per-terminal mode: `TAP` (parallel load to ground), `END` (1 neighbor -> grounds the island), `IN_LINE` (2 opposite neighbors + true bridge -> series load between both sides).
- **Entity wiring**: `Core` / `MiniCore` = supply; `Terminal` = passing + aggregates the loads mounted in its sockets; `Wire` / `Lever` = passing; turrets/shields own their `PowerUserComponent` (resistance lives on the plugin, not the terminal).
- **Hover readout**: `core/components/tooltip_component.gd` appends `get_power_stats()` from the hovered target. Implemented in `scenes/plugins_turrets/plugins.gd` (turrets/shields) and `core/terminal/{terminal,wire,lever,core}.gd`.
- **Signals**: New power events live in `_global/signal_bus.gd` under `#region Power`: `power_supply_voltage_changed`, `power_user_changed`, `power_passing_changed`, `power_node_voltage_changed`.
- **Test scene**: `_debug/power_test/power_test.tscn` (headless integration test).
