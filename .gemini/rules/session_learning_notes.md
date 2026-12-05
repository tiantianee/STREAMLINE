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
