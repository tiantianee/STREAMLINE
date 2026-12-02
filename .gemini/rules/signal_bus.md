---
description: Require all cross-script signals to be placed in SignalBus and grouped with #region.
---

# SignalBus Convention

- **All signals** added in the future must be placed in `_global/signal_bus.gd` (`SignalBus`) rather than on individual scripts.
- Group related signals together using `#region <Purpose>` and `#endregion` blocks when there are multiple signals for one purpose.
