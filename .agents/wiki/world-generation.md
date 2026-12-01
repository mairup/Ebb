---
title: 2D world generation
updated: 2026-12-01
tags: [godot, procedural-generation, tilemap, ebb]
---

# 2D world generation

Ebb is a top-down 2D survival game (Godot 4.7, GDScript only). This page is the working note
on how a seed becomes the map the player walks on. Index: [[index]]. The drawing half is
[[dual-grid-rendering]].

## Pipeline

```text
seed
 ├─ noise layers (elevation, moisture, temperature, one FastNoiseLite each)
 ├─ biome grid      Vector2i cell → BiomeData.Biome
 ├─ props           resources, food, obstacles, spawn points
 └─ save             seed + player-made deltas, never the full map
```

| Stage | Owns | Must not touch |
| --- | --- | --- |
| Generation | seed, noise, biome grid, prop lists | scene tree, nodes, player state |
| Rendering | atlas lookup, `TileMapLayer`s | noise, thresholds, RNG |
| Save | seed, deltas, version | generated-but-untouched terrain |

Generation is plain data in, plain data out: pure functions over `Vector2i` cells that return
dictionaries and arrays. That keeps it testable without a window and lets the renderer be
swapped or extended without touching generation rules.

## Determinism

One seed reproduces one world — that is what makes bugs replayable and seeds shareable.
Every random decision draws from an RNG the generator owns.

- `RandomNumberGenerator`: set `seed`, read or write `state` to resume mid-sequence, draw with
  `randi_range(from, to)`, `randf()`, `randf_range(from, to)`, `rand_weighted(weights)`.
- Derive one child stream per system (layout, props, loot) from the world seed, so adding a roll
  in one system does not reshuffle another.
- `FastNoiseLite` per layer: `seed`, `noise_type` (`TYPE_SIMPLEX`, `TYPE_PERLIN`,
  `TYPE_VALUE_CUBIC`, `TYPE_CELLULAR`), `frequency`, `fractal_type` (`FRACTAL_FBM`,
  `FRACTAL_RIDGED`), `fractal_octaves`. Sample with `get_noise_2d(x, y)` or
  `get_noise_2dv(v)`; values sit roughly in -1..1.
- Never global `randf()` / `randi()`: the global stream depends on call order across the whole
  game, so a UI change can move a forest.

```gdscript
class_name WorldNoise
extends RefCounted

const SALT_ELEVATION := 0x1A2B
const SALT_MOISTURE := 0x3C4D

static func make_layer(world_seed: int, salt: int, frequency: float) -> FastNoiseLite:
	var noise := FastNoiseLite.new()
	noise.seed = world_seed ^ salt
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX
	noise.frequency = frequency
	noise.fractal_type = FastNoiseLite.FRACTAL_FBM
	noise.fractal_octaves = 4
	return noise
```

## Biomes

`BiomeData.Biome` is the enum the whole project agrees on (`DIRT`, `GRASS`, `WHITE`, `RED`).
The generator's output is a dictionary of cells to biomes:

```gdscript
var world: Dictionary[Vector2i, int] = {}   # Vector2i cell → BiomeData.Biome
```

Cells missing from the dictionary are `BiomeData.Biome.DIRT` — the renderer already treats an
absent cell that way, so the dictionary only has to hold what is not plain dirt.

Sample the noise layers per cell, map the pair to a biome through an explicit threshold table,
and keep that table as `const` next to the sampler with a comment saying where each value came
from (measurement, design choice, or a spec). Thresholds are the game's feel; they should be
reviewable in one screen.

## Chunking and streaming

The world is "infinite" by design, but tiles are not:

- `TileMapLayer` serializes cell coordinates as 16-bit signed integers, **-32768 to 32767**.
  Tiles outside that range wrap when saved. A chunk manager either stays inside the range or
  re-bases the world origin when the player travels far.
- Partition work into chunks (16×16 to 100×100 tiles) and keep the 3×3 ring of chunks around
  the player loaded; drop the rest.
- Generate off the main thread (`WorkerThreadPool`), then apply the result in the main thread
  with `call_deferred(...)` — scene-tree changes are main-thread only.
- `TileMapLayer.physics_quadrant_size` (default 16) groups cells before merging collision
  shapes and affects the coordinates returned by `get_coords_for_body_rid()`. Set it to 1 where
  exact cells matter (harvesting a specific tree, destructible terrain).

## Persistence: seed plus delta

Save the seed and only what the player changed: harvested or removed props, placed objects,
anything the generator would not reproduce. Untouched terrain is regenerated from the seed on
load, so a save stays small and a world stays reproducible. Version the save format and migrate
in one place.

## Scattering props

Even spacing beats white noise. Pure `randf()` placement clumps trees and leaves holes; a
Poisson-disc sampler (Bridson) with a per-biome minimum distance spreads resources naturally
while still being seed-driven.

## Validation

Generation is only done when the result is playable:

- flood-fill from the spawn: every walkable region the player can reach is connected;
- the spawn is safe and not sealed in;
- required resources are reachable without equipment the player does not have yet.

Validate on the generated data, reject and regenerate with a derived seed, or repair in place.
Tune with the seed fixed so each parameter change is visible, then sweep many seeds and report
the failure rate rather than eyeballing a single world.

## Verification

```bash
# refresh the class_name and import caches after adding scripts or textures
godot --headless --path . --import

# smoke run, then read the log: Godot exits 0 even after runtime script errors
godot --headless --path . --quit-after 120 > run.log 2>&1
grep -nE "SCRIPT ERROR|^ERROR:" run.log
```

`--check-only --script <file>` parses a single file in isolation and does not load Autoloads,
so a script that uses one fails with a false `Identifier not found`. Use it only for
self-contained scripts; otherwise rely on `--import` plus the smoke run.

Pure generation logic runs headless without the game scene:

```gdscript
# res://tests/test_world_gen.gd
extends SceneTree

func _initialize() -> void:
	var failed := 0
	var a := WorldGenerator.generate(1234)
	var b := WorldGenerator.generate(1234)
	if a != b:
		failed += 1
		push_error("same seed produced different worlds")
	print("Results: %d failed" % failed)
	quit(1 if failed > 0 else 0)
```

## Pitfalls

- `TileMap` is deprecated since 4.3 — everything here is `TileMapLayer` (see the
  `godot-tilemap` skill).
- World cells and display cells differ by a factor of two in the dual grid; convert in one
  place, never ad hoc.
- `.map()` returns an untyped `Array`; assign into a typed array with `.assign()` (see the
  `godot-gdscript` skill).
- Never hand-edit `.uid`, `.import`, or the `tile_map_data` byte array inside a `.tscn`.
- Noise parameters are part of the save contract: changing them changes every existing world,
  so bump a generator version when you tune them.

See also: [[index]], [[dual-grid-rendering]].
