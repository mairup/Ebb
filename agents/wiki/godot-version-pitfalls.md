---
title: Godot version pitfalls (4.3 → 4.7)
updated: 2026-12-01
tags: [godot, gotchas, migration, ebb]
---

# Godot version pitfalls (4.3 → 4.7)

What changed per release in the systems a 2D survival game actually uses, plus the APIs language
models still invent. Sources and tooling: [[godot-knowledge-sources]]. Verification recipe:
`agents/skills/godot-gdscript`. Index: [[index]].

The engine baseline for this project is 4.7 (`godot --version` reports
`4.7.2.stable.official.ed1daf0bf` on the build host). Most Godot material in model training data
predates 4.3, so the traps below are the common failure mode, not the exotic one.

## Per release

| Release | Change | What breaks |
| --- | --- | --- |
| **4.3** | `TileMap` deprecated in favour of `TileMapLayer` | `set_cell()` lost its leading layer-index argument — every copied Godot 3/4.0–4.2 snippet is wrong. One node per layer now, not a layer int. |
| **4.4** | Typed dictionaries (`Dictionary[Vector2i, ChunkData]`), `.uid` files | Plain `Dictionary` lookups return `Variant` and kill `:=` inference; `.uid` files are generated — commit them, never hand-edit, never resolve conflicts by hand. |
| **4.5** | `TileMapLayer` physics chunking on by default; `@abstract` classes; variadic arguments | `get_coords_for_body_rid()` returns imprecise coordinates unless `physics_quadrant_size = 1` — silently breaks destructible terrain and tool-hit resource harvesting. |
| **4.6** | `AStar2D`/`AStarGrid2D` return an empty path when `from_id` sits on a disabled or solid cell; `get_theme_*_override` getters removed | Pathfinding that used to wander now freezes — e.g. wildlife AI when a player walls over its spawn tile. Check for an empty path explicitly. Theme introspection must go through `has_theme_*_override()` first. |
| **4.7** | Return-type inheritance enforced on overridden methods; property setters no longer fire when mutating one element of a packed array | An override with a wider/narrower return type now fails to compile; `packed_array[i] = x` bypasses your custom `set`, so invariants enforced in setters stop holding. Assign the whole array back, or use `Array[T]` when the setter matters. |

## APIs that do not exist (or are Godot 3)

Language models emit these constantly; treat any of them as a compile error to fix, not a style
nit:

| Wrong | Correct |
| --- | --- |
| `yield(obj, "signal")` | `await obj.signal` |
| `export var x`, `onready var y` | `@export var x`, `@onready var y` |
| `KinematicBody2D` | `CharacterBody2D` |
| `instance()` | `.instantiate()` |
| `connect("sig", self, "method")` | `sig.connect(method)` |
| `Input.is_action_down(...)` | `Input.is_action_pressed(...)` |
| `get_node_by_name(...)` | `get_node(...)` / `%UniqueName` |
| `move_and_slide_with_snap(...)` | `move_and_slide()` (snap via `floor_snap_length`) |

Two more that bite without an obvious error: **`inference_on_variant`** — passing a `Variant`
inferred local into `maxf()`/`clampf()` warns and can misbehave, so annotate the local — and
**silent `await` drops** — `await` on something that is not a signal/coroutine returns
immediately, so the rest of the function runs out of order with no warning.

## Verification caveats

- `godot --headless --check-only --script file.gd` parses one file **in isolation**: Autoloads are
  not registered, so a correct script reports `Identifier not found`. Only use it for scripts with
  no Autoload dependency.
- Godot exits with status **0** even after runtime script errors. Grep the log.
- Run `--import` after adding scripts with `class_name` or new textures/tilesets, or the global
  class cache is stale.
- `TileMapLayer.tile_map_data` lives in `.tscn` files as an opaque `PackedByteArray` — never
  hand-edit it; go through the editor or `set_cell()`.

```bash
godot --headless --path . --import
godot --headless --path . --quit-after 300 > run.log 2>&1
grep -nE "SCRIPT ERROR|^ERROR:" run.log
```

## Related limits

- `TileMapLayer` cells span −32768…32767 per layer; the editor's brush degrades past roughly
  500×500 cells. Partition large worlds into 16×16–100×100 chunks and keep at most 9 loaded
  around the player.
- Chunk generation belongs off the main thread (`WorkerThreadPool` + `call_deferred()` to apply
  results), which is also the only way to keep the frame budget steady while streaming.
