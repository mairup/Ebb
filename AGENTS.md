# Agent guide — Ebb

2D top-down survival game in Godot 4.7 (Forward Plus). Player wanders procedurally generated
terrain, loses health over time, and restores it with food and pickups.

## Skills

This repository keeps agent skills in `agents/skills/` (Agent Skills format). Read the matching
skill before starting work of that kind:

| Skill | Use for |
| --- | --- |
| `godot-gdscript` | Writing or reviewing GDScript, world generation, scene wiring |
| `godot-tilemap` | `TileMapLayer`, `TileSet`, runtime `set_cell`, terrain autotiling |
| `code-design-style` | Design and style rules for any code change or review |
| `create-plan` | Producing an implementation plan before changing code |
| `systematic-debugging` | Diagnosing a bug before attempting a fix |
| `requesting-code-review` | Pre-commit verification: security scan, tests, review |

## Knowledge (wiki)

Design notes that are not procedures live in `agents/wiki/` — open `agents/wiki/index.md`
first (world generation, dual-grid rendering, items and inventory, player and controls, Godot
knowledge sources, version pitfalls). Plain Markdown in the repository: every agent and teammate
reads the same text from their own checkout, no server or account involved.

## Project conventions

- Godot 4.7, GDScript only; hard tabs, UTF-8, no trailing semicolons.
- Type every boundary: parameters, return types, `@export`, `@onready`, members.
- World generation owns its seeded `RandomNumberGenerator` / `FastNoiseLite`; never use global
  `randf()` / `randi()` state. Keep generation logic pure and pass results to `DualGridManager`.
- Never hand-edit `.uid` or `.import` files.
- One logical change per commit.
- Verify headlessly before claiming a change works: `godot --headless --path . --import` after
  adding scripts or textures, then `godot --headless --path . --quit` (or `--quit-after N`) and
  grep the log for `SCRIPT ERROR` — Godot exits 0 even after runtime script errors.
  `--check-only --script <file>` parses one file in isolation without Autoloads, so use it only
  for self-contained scripts.
