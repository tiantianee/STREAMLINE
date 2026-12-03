---
description: Avoid hardcoded deep node paths and directory paths; prefer %UniqueName or @export references.
---

# Avoid Hardcoded Node & Directory Paths

- **Scene Node References**: Do NOT use deep hardcoded child paths (e.g., `$CenterContainer/MainPanel/MarginContainer/VBoxContainer/CloseButton`).
- **Preferred Alternatives**:
  1. Mark target nodes with `unique_name_in_owner = true` in the `.tscn` and reference them via `get_node_or_null("%NodeName")` with null-safe checks.
  2. Or use `@export var target_node: NodeType` for inspector-assigned references.
- **Resource/Scene Paths**: Prefer `@export var scene: PackedScene` over hardcoded `load("res://...")` paths inside functions when possible.
