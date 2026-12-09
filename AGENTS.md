# Agent guide — Ebb

2D top-down survival game in Godot 4.7 (GL Compatibility).

## Skills

This repository keeps agent skills in `agents/skills/` (Agent Skills format). Read the matching
skill before starting work of that kind:

| Skill | Use for |
| --- | --- |
| `godot-gdscript` | Writing or reviewing Godot 4.7 GDScript, scene wiring, headless verification |
| `godot-tilemap` | `TileMapLayer`, `TileSet`, runtime `set_cell`, terrain autotiling |
| `procedural-gen` | Seeded RNG, noise terrain/biomes, dungeon/cave/WFC layouts, loot tables, seed sweeps |
| `code-design-style` | Design and style rules for any code change or review |
| `create-plan` | Producing an implementation plan before changing code |
| `systematic-debugging` | Diagnosing a bug before attempting a fix |
| `requesting-code-review` | Pre-commit verification: security scan, tests, review |

## Knowledge (wiki)

Reusable Godot 4.7 reference material lives in `agents/wiki/` — open `agents/wiki/index.md`
first (vetted Godot knowledge sources and 4.3 → 4.7 version pitfalls). Keep game-specific
snapshots out of `agents/`; inspect the codebase directly for current game state.

## Project conventions

- Godot 4.7, GDScript only; hard tabs, UTF-8, no trailing semicolons.
- Type every boundary: parameters, return types, `@export`, `@onready`, members.
- Own and seed explicit `RandomNumberGenerator` / `FastNoiseLite` instances in procedural
  generation; never use global `randf()` / `randi()` state. Keep generation logic pure and
  decoupled from rendering/scene-tree mutation.
- Never hand-edit `.uid` or `.import` files.
- One logical change per commit.
- Verify headlessly before claiming a change works: `godot --headless --path . --import` after
  adding scripts or textures, then `godot --headless --path . --quit` (or `--quit-after N`) and
  grep the log for `SCRIPT ERROR` — Godot exits 0 even after runtime script errors.
  `--check-only --script <file>` parses one file in isolation without Autoloads, so use it only
  for self-contained scripts.

## Session context

Open the Obsidian vault in Studio/ and read Studio/Start here.md at the start of each session. Follow its handoff routine before finishing work.
