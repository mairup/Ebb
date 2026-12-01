---
name: godot-gdscript
description: "Use when writing or reviewing Godot 4 GDScript in Ebb."
license: MIT
metadata:
  author: Mai Rupnik, Hermes Agent
  tags: godot, gdscript, game-dev, functional, procedural-generation, ebb
---

# Godot 4 & GDScript (Ebb)

## When to Use

- Writing, refactoring, or reviewing `.gd` scripts or scene integrations in Ebb.
- Designing procedural world generation, biome rules, chunk streaming, or shared game data in GDScript.

## 1. Ebb Project Baseline

- **Engine:** Godot 4.7 (`Forward Plus`, `config/features=PackedStringArray("4.7", "Forward Plus")`, viewport `1920x1080` with `1280x720` window override and `canvas_items` stretch).
- **Formatting:** Hard tabs (`tab_size = 4`), UTF-8 (`.editorconfig`), no trailing semicolons, and `##` doc comments with Godot BBCode (`[param ...]`, `[enum ...]`, `[codeblock]`) on public APIs (see `scripts/dual_grid_manager.gd`).
- **Ownership boundary:** Procedural world generation (`scripts/world_generation/`, `DualGridManager`, `BiomeData`) couples to the renderer through `DualGridManager.render_world(world: Dictionary)` and `DualGridManager.update_cells(world_cells: Array)`. Keep world generation decoupled from player movement and inventory scripts.
- **Generated files:** Never hand-edit `.uid` or `.import` files; let Godot manage them.
- **Design notes:** `.agents/wiki/` holds the reasoning behind the code — `world-generation.md` (pipeline, determinism, chunking, persistence) and `dual-grid-rendering.md` (masks, biome blocks, tiers). Read the relevant page before changing generation rules or the renderer's contract.

## 2. Functional Style in GDScript

Prefer functional, expression-oriented pipelines wherever GDScript supports them cleanly: chained `.filter()`, `.map()`, `.reduce()`, `.any()`, and `.all()`, pure helper functions, `match` blocks for exhaustive enum/state dispatch, and inline conditionals (`a if condition else b`).

Account for GDScript's three syntax quirks explicitly:

1. **Verbose inline functions:** GDScript has no arrow syntax or implicit return — every anonymous function requires both `func` and `return` (`func(item: Item) -> bool: return item.throwable`). Extract a named private helper (`_is_edible`) once a lambda exceeds one line or is reused.
2. **Multi-line method chaining:** GDScript treats newlines as statement terminators. Wrap multi-line chains in outer parentheses instead of trailing backslashes:

```gdscript
var walkable_cells := (
	chunk_cells
	.filter(func(cell: Vector2i) -> bool: return _is_in_bounds(cell))
	.map(func(cell: Vector2i) -> BiomeData.Biome: return _sample_biome(cell))
)
```

3. **Typed arrays break on `.map()`:** `.filter()` preserves the element type of a typed `Array[T]`, whereas `.map()` always returns an untyped `Array`. Never assign a `.map()` result directly to a statically typed `Array[T]` — declare the target typed array and populate it with `.assign()`:

```gdscript
var edible_items: Array[Item] = items.filter(func(item: Item) -> bool: return not item.throwable)

var item_ids: Array[int] = []
item_ids.assign(edible_items.map(func(item: Item) -> int: return item.item_ID))
```

### When to Stay Imperative

- In hot inner loops (chunk generation over thousands of `Vector2i` cells, per-frame `_physics_process`, or dual-grid neighbor masks), prefer a plain `for` loop writing into a pre-sized `Packed*Array` or `Dictionary` to avoid intermediate array allocations and per-element `Callable` call overhead.
- Keep pure computation separate from scene-tree mutation: compute data structures (`Dictionary` of `Vector2i -> BiomeData.Biome`, spawn lists) in pure functions, then pass the result to `DualGridManager` or scene spawners.

## 3. Godot 4.7 Static Typing & Architecture

- **Annotate all boundaries:** Put explicit types on every function parameter, return type (`-> void`, `-> int`, `-> BiomeData.Biome`), `@export`, `@onready`, and member variable.
- **Safe type inference (`:=`):** Use `:=` only when the right-hand side has a statically known type. Untyped `Dictionary`/`Array` lookups return `Variant` — annotate the variable explicitly (e.g., `var atlas: Vector2i = NEIGHBOR_TO_ATLAS[mask]`).
- **Typed collections:** Prefer `Array[T]` and `Dictionary[K, V]` (Godot 4.4+) for internal world-gen structures; match untyped `Dictionary` / `Array` at existing public boundaries (`DualGridManager.render_world`, `update_cells`).
- **Modern Godot 4 nodes:** Use `TileMapLayer` (never deprecated `TileMap`). Define reusable data blueprints as `Resource` subclasses with `class_name` rather than raw nested dictionaries.
- **Node wiring:** Call down, signal up. Prefer `@export` node/resource references or signals over hardcoded cross-branch `get_node(...)` lookups.
- **Deterministic procedural generation:** Never rely on global `randf()` / `randi()` state in world generation. Own and seed explicit `RandomNumberGenerator` and `FastNoiseLite` instances per world/chunk so any seed reproduces the exact same world.
- **Constants with provenance:** Define tuning knobs (`const` or `@export`) with a brief comment stating why that value was chosen (tile atlas layout, measurement, or design choice).

## 4. Verification

Run checks with the Godot 4.7 binary (`godot`, or the full path to it), from the project root:

```bash
# Refresh the class_name and import caches after adding scripts or textures
godot --headless --path . --import

# Smoke-run the project and read the log: Godot exits 0 even after runtime script errors,
# and --check-only parses a single file in isolation, so Autoloads are not registered.
godot --headless --path . --quit-after 120 > run.log 2>&1
grep -nE "SCRIPT ERROR|^ERROR:" run.log
```

`--check-only --script <file>` is still useful for a self-contained script with no Autoload
dependency. Pin the engine version teammates and CI use, so everyone parses the same GDScript. For pure world-generation logic (noise thresholds, biome distribution, chunk determinism), exercise functions headlessly via a lightweight `SceneTree` script (`godot --headless --path . --script <test_script.gd>`, exit non-zero on failure) rather than manual editor clicks alone.
