---
description: Architecture and ASCII Flow Map of the power components, PowerNetwork solver, terminal modes, and hover readout.
---

# Power System Architecture & Flow Map

## Key Components
- **`PowerComponent`** (`core/components/power/power_component.gd`): Base class; caches the owning entity's `GridBody` once.
- **`PowerSupplyComponent`** (`power_supply_component.gd`): Fixed voltage source (`Core` / `MiniCore`, 12 V). Tracks the island current.
- **`PowerUserComponent`** (`power_user_component.gd`): Load with `resistance` and `min_voltage`; writes `delivered_voltage/current/power`.
- **`PowerPassingComponent`** (`power_passing_component.gd`): Cardinal ports, one-way `output_mask`, lever `is_open`, solved `node_voltage`.
- **`PowerIndicatorComponent`** (`power_indicator_component.gd`): Unpowered icon and parent darkening.
- **`PowerNetwork`** (`core/terminal/PowerNetwork.gd`): Collects records, builds adjacency, finds islands/reachability, resolves terminal modes, solves nodal analysis (Gauss-Seidel), writes results back.
- **`Terminal`** (`core/terminal/terminal.gd`): Passing conductor; aggregates mounted plugin loads; refreshes sockets.
- **`SignalBus`** (`_global/signal_bus.gd`, `#region Power`): `power_supply_voltage_changed`, `power_user_changed`, `power_passing_changed`, `power_node_voltage_changed`.

## ASCII Flow Map

```text
[1. WHO IS ON THE BOARD]
PowerNetwork._collect_records()
  ├─ "power_supply"  -> PowerRecord.supply    (Core / MiniCore)
  ├─ "power_user"    -> PowerRecord.users     (loads: turrets, shields)
  ├─ "power_passing" -> PowerRecord.passing   (Wire / Lever / Terminal)
  └─ _append_mounted_users()
       └─ Terminal.get_mounted_power_users() -> record.users
       (SIMPLE: list every battery, machine and pipe; turrets inside a terminal count as that terminal's machines)

[2. WHO TOUCHES WHOM]
PowerNetwork._build_adjacency()
  └─ each occupied cell -> 4 neighbor cells
       ├─ forward  = _can_emit(A, dir) and _can_receive(B, -dir)
       ├─ backward = _can_emit(B, -dir) and _can_receive(A, dir)
       ├─ undirected = forward or backward
       └─ directed   = forward
  (SIMPLE: two pieces are linked only if their "doors" face each other; a closed lever has no doors)

[3. SEPARATE INTO ISLANDS]
_find_islands()    -> undirected flood
_find_reachable()  -> directed flood from supplies
  (SIMPLE: pieces that touch form one island; then mark what power can really reach)

[4. TERMINAL: TAP, END OR SERIES?]
_resolve_terminal_modes()
  ├─ 1 side -> MODE_END
  │    (SIMPLE: last stop; its turret goes to ground and closes the loop)
  ├─ 2 opposite sides and no other path -> MODE_IN_LINE
  │    (SIMPLE: it is a bridge; its turret sits in the middle = series)
  └─ otherwise -> MODE_TAP
       (SIMPLE: a junction; its turret taps the line = parallel)

[5. BUILD THE CIRCUIT]
_uf_reset() ; _uf_union()
  ├─ merge everything joined by wire into one electrical node
  └─ keep IN_LINE terminals split
       (SIMPLE: wire = the same point; a series terminal holds two points apart)
  ├─ loads:  1/R between their two points (ground for taps/ends)
  └─ supply: fixed at 12 V (ground = 0 V)

[6. SOLVE]
_solve_conductances()
  └─ Gauss-Seidel repeats until stable
       (SIMPLE: guess every voltage, then fix them little by little until nothing changes)

[7. WRITE BACK]
  ├─ user.apply_voltage(|v_a - v_b|)
  │    └─ I = V / R ; P = V * I
  ├─ passing.set_node_voltage(...)
  ├─ Terminal.refresh_socket_power()
  │    └─ Socket.set_voltage / set_powered
  └─ supply.delivered_current = current leaving its node (KCL)
       (SIMPLE: tell each machine its volts and amps, and switch its socket on or off)

[8. CONSUMERS]
Socket.set_voltage / set_powered
  └─ SocketMountComponent
       └─ BasicTurret._on_power_changed()
            ├─ TargetableComponent.set_targetable(on)
            └─ Hurtbox.set_active(on)
            (SIMPLE: a powered turret can aim and shoot; an unpowered one cannot)

[9. HOVER TOOLTIP]
TooltipComponent._refresh_stats()
  └─ _get_power_stats() -> target.get_power_stats()
       ├─ Turret / Shield -> V / I / R from its own PowerUserComponent
       ├─ Terminal        -> line V + total I + equivalent R + sockets
       ├─ Wire / Lever    -> line V
       └─ Core            -> source V + island I
       (SIMPLE: hover a thing and it tells you its volts, amps and ohms)
```
