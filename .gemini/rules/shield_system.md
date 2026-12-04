---
description: Architecture and ASCII Flow Map of the ShieldPlugin, Plugins damage pipeline, UpgradePanel, and ShieldIndicator.
---

# Shield System Architecture & Flow Map

## Key Components
- **`Plugins`** (`scenes/plugins_turrets/plugins.gd`): Base class for all mountable plugins (`BasicTurret`, `ShieldPlugin`, future plugins). Owns layer-6 `shield_detector`, `_shield_sources`, `_under_shield_protection`, and `take_damage()`.
- **`ShieldPlugin`** (`scenes/plugins_turrets/shield_plugin.gd`): Extends `Plugins`. Projects `ProtectionArea` on layer 6 (`SHIELD_LAYER_MASK = 1 << 5`) with `SHIELD_PROVIDER_META = self`. Owns `_current_protection`, `_recharge_timer`, `absorb_damage()`, recharge in `_process()`, `UpgradePanel` interaction, and selection perimeter `_draw()`.
- **`ShieldIndicator`** (`scenes/ui/health/shield_indicator.gd`): Extends `HealthIndicator`. Listens to `SignalBus.shield_hp_changed` and displays `"current / max"` or `"Recharging... Xs"` when `_current_protection <= 0`.
- **`SignalBus`** (`_global/signal_bus.gd`, `#region Shield`): `shield_coverage_changed`, `shield_hp_changed`, `shield_depleted`, `shield_restored`.

## ASCII Flow Map

```text
[1. COVERAGE DETECTION]
ShieldPlugin._ready()
  └─ ProtectionArea: collision_layer = 6 (SHIELD_LAYER_MASK), mask = 0, meta = self
       │
       ▼ (overlaps)
Plugins._ready() (BasicTurret / future plugins)
  └─ shield_detector: collision_layer = 0, mask = 6
       ├─ area_entered -> _shield_sources[area] = provider
       │               -> provider.on_plugin_covered(self)
       │               -> SignalBus.shield_coverage_changed(self, provider, true)
       └─ area_exited  -> _shield_sources.erase(area)
                       -> provider.on_plugin_uncovered(self)
                       -> SignalBus.shield_coverage_changed(self, provider, false)

[2. DAMAGE & RECHARGE PIPELINE]
Enemy Hit -> Hurtbox.damaged
  └─► Plugins._on_hurtbox_damaged() -> Plugins.take_damage(amount)
        ├─ if _under_shield_protection:
        │     for provider in _shield_sources:
        │       remaining = provider.absorb_damage(remaining, self)
        │         ├─ if _current_protection <= 0: return damage (ProtectionArea stays active!)
        │         ├─ absorbed = min(_current_protection, damage)
        │         ├─ _current_protection -= absorbed
        │         ├─ _recharge_timer = get_interval()
        │         ├─ SignalBus.shield_hp_changed(self, _current_protection, max)
        │         ├─ if _current_protection <= 0: SignalBus.shield_depleted(self)
        │         └─ return damage - absorbed
        └─ if health and remaining > 0:
              health.damage(remaining)

ShieldPlugin._process(delta)
  └─ if _current_protection < get_shield_protection():
        _recharge_timer -= delta
        if _recharge_timer <= 0:
          _current_protection = get_shield_protection()
          SignalBus.shield_restored(self)
          SignalBus.shield_hp_changed(self, _current_protection, max)

[3. UI & SELECTION]
Left-click ShieldPlugin -> InteractComponent -> ShieldPlugin.start_interaction()
  └─► SignalBus.upgradable_clicked(self) -> UpgradePanel.bind_target(self)
        ├─ SignalBus.upgrade_panel_toggled(true, self)
        │    └─► ShieldPlugin._on_upgrade_panel_toggled() -> _is_selected = true -> _draw()
        └─ UpgradePanel._refresh_stats() -> get_shield_protection(), get_interval()

SignalBus.shield_hp_changed -> ShieldIndicator._on_shield_hp_changed()
  ├─ current_hp <= 0 -> _process() shows "Recharging... Xs"
  └─ current_hp > 0  -> HealthIndicator._on_health_changed() shows "current / max"
```
