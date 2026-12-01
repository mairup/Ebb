---
name: godot-gdscript
description: "Use when writing or reviewing Godot 4.7 GDScript."
license: MIT
metadata:
  author: Mai Rupnik, Hermes Agent
  tags: godot, gdscript, game-dev, functional, procedural-generation
---

# Godot 4.7 & GDScript

## When to Use

- Writing, refactoring, or reviewing `.gd` scripts or scene integrations in Godot 4.7.
- Designing procedural generation, data models, or gameplay systems in GDScript.

## 1. Formatting & Generated Files

- **Engine baseline:** Godot 4.7 (`TileMapLayer`, typed `Dictionary[K, V]`, `@abstract`, variadic arguments).
- **Formatting:** Hard tabs (`tab_size = 4`), UTF-8, no trailing semicolons, and `##` doc comments with Godot BBCode (`[param ...]`, `[enum ...]`, `[codeblock]`) on public APIs.
- **Generated files:** Never hand-edit `.uid`, `.import`, or `tile_map_data` byte arrays in `.tscn` files; let Godot manage them.

## 2. Functional Style in GDScript

Prefer functional, expression-oriented pipelines wherever GDScript supports them cleanly: chained `.filter()`, `.map()`, `.reduce()`, `.any()`, and `.all()`, pure helper functions, `match` blocks for exhaustive enum/state dispatch, and inline conditionals (`a if condition else b`).

Account for GDScript's three syntax quirks explicitly:

1. **Verbose inline functions:** GDScript has no arrow syntax or implicit return — every anonymous function requires both `func` and `return` (`func(n: int) -> bool: return n > 0`). Extract a named private helper (`_is_valid`) once a lambda exceeds one line or is reused.
2. **Multi-line method chaining:** GDScript treats newlines as statement terminators. Wrap multi-line chains in outer parentheses instead of trailing backslashes:

```gdscript
var sampled_cells := (
	chunk_cells
	.filter(func(cell: Vector2i) -> bool: return _is_in_bounds(cell))
	.map(func(cell: Vector2i) -> int: return _sample_terrain(cell))
)
```

3. **Typed arrays break on `.map()`:** `.filter()` preserves the element type of a typed `Array[T]`, whereas `.map()` always returns an untyped `Array`. Never assign a `.map()` result directly to a statically typed `Array[T]` — declare the target typed array and populate it with `.assign()`:

```gdscript
var visible_nodes: Array[Node2D] = nodes.filter(func(n: Node2D) -> bool: return n.visible)

var positions: Array[Vector2] = []
positions.assign(visible_nodes.map(func(n: Node2D) -> Vector2: return n.global_position))
```

### When to Stay Imperative

- In hot inner loops (chunk generation over thousands of `Vector2i` cells, per-frame `_physics_process`, or neighbor-mask sweeps), prefer a plain `for` loop writing into a pre-sized `Packed*Array` or `Dictionary` to avoid intermediate array allocations and per-element `Callable` call overhead.
- Keep pure computation separate from scene-tree mutation: compute plain data structures (`Dictionary`, `Array`, `Packed*Array`) in pure functions, then hand the result to rendering or scene spawners.

## 3. Godot 4.7 Static Typing & Architecture

- **Annotate all boundaries:** Put explicit types on every function parameter, return type (`-> void`, `-> int`, `-> Vector2i`), `@export`, `@onready`, and member variable.
- **Safe type inference (`:=`):** Use `:=` only when the right-hand side has a statically known type. Untyped `Dictionary`/`Array` lookups return `Variant` — annotate the variable explicitly (e.g., `var coord: Vector2i = lookup[key]`).
- **Typed collections:** Prefer `Array[T]` and `Dictionary[K, V]` (Godot 4.4+) wherever the element types are known.
- **Modern Godot 4 nodes:** Use `TileMapLayer` (never deprecated `TileMap`). Define reusable data blueprints as `Resource` subclasses with `class_name` rather than raw nested dictionaries.
- **Node wiring:** Call down, signal up. Prefer `@export` node/resource references or signals over hardcoded cross-branch `get_node(...)` lookups.
- **Deterministic procedural generation:** Never rely on global `randf()` / `randi()` state in procedural generation. Own and seed explicit `RandomNumberGenerator` and `FastNoiseLite` instances per generator/chunk so any seed reproduces the exact same output.
- **Constants with provenance:** Define tuning knobs (`const` or `@export`) with a brief comment stating why that value was chosen (specification, measurement, or design choice).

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

`--check-only --script <file>` is still useful for a self-contained script with no Autoload dependency. Pin the engine version teammates and CI use, so everyone parses the same GDScript. For pure logic (noise thresholds, biome distribution, chunk determinism), exercise functions headlessly via a lightweight `SceneTree` script (`godot --headless --path . --script <test_script.gd>`, exit non-zero on failure) rather than manual editor clicks alone.
