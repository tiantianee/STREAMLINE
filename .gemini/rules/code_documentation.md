---
description: Require caller/mutation comments above functions and an ASCII Flow Map after code changes.
---

# Code Documentation & Flow Map Convention

- **Function Comments**: Before every new or modified function, write a concise comment explaining:
  1. **Callers**: Who calls this function (and from which file(s)).
  2. **Behavior & Mutations**: What it does and which state/variables it mutates.
- **ASCII Flow Map**: After finishing code generation or a fix, include a clear ASCII Flow Map showing how the data/events flow through the updated system.
