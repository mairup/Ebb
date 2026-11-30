# Agent guide — Ebb

2D top-down survival game in Godot 4.7 (Forward Plus). Player wanders procedurally generated
terrain, loses health over time, and restores it with food and pickups.

## Skills

This repository keeps agent skills in `.agents/skills/` (Agent Skills format). Read the matching
skill before starting work of that kind:

| Skill | Use for |
| --- | --- |
| `godot-gdscript` | Writing or reviewing GDScript, world generation, scene wiring |
| `code-design-style` | Design and style rules for any code change or review |
| `create-plan` | Producing an implementation plan before changing code |
| `systematic-debugging` | Diagnosing a bug before attempting a fix |
| `requesting-code-review` | Pre-commit verification: security scan, tests, review |

## Project conventions

- Godot 4.7, GDScript only; hard tabs, UTF-8, no trailing semicolons.
- Type every boundary: parameters, return types, `@export`, `@onready`, members.
- World generation owns its seeded `RandomNumberGenerator` / `FastNoiseLite`; never use global
  `randf()` / `randi()` state. Keep generation logic pure and pass results to `DualGridManager`.
- Never hand-edit `.uid` or `.import` files.
- One logical change per commit; no agent self-attribution in code, comments, or commit messages.
- Verify headlessly before claiming a change works:
  `godot --headless --path . --check-only --script <file>` and `godot --headless --path . --quit`.
