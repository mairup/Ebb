---
title: Dual-grid rendering
updated: 2026-12-01
tags: [godot, tilemap, dual-grid, ebb]
---

# Dual-grid rendering (`DualGridManager`)

How the biome grid from [[world-generation]] becomes tiles. Implementation:
`scripts/dual_grid_manager.gd`; biome list: `scripts/biome_data.gd`. Index: [[index]].

## Why a dual grid

A tile that must blend with its neighbours needs to know all four neighbours, but a cell of
square tiles has only edge neighbours — corners are ambiguous. The dual grid offsets a second
grid by half a tile: every **display cell** sits on the corner between four **world cells**,
so one tile encodes the full 2×2 situation and coastlines/edges look organic instead of blocky.

```text
world cells      display cells

 a  b               +--+--+
 c  d               |  |  |
                    +--+--+
                    |  |  |
                    +--+--+
```

Each world cell touches four display cells: `c`, `c + (1, 0)`, `c + (0, 1)`, `c + (1, 1)`.
That is exactly how `update_cells()` expands a change, and why one changed world cell never
needs more than those four redraws.

## How a display cell is chosen

1. Build a 4-bit mask from the four world cells around the display cell (`d`):
   `TL = d + (-1, -1)`, `TR = d + (0, -1)`, `BL = d + (-1, 0)`, `BR = d + (0, 0)`,
   bits `1, 2, 4, 8` respectively.
2. For a candidate biome, a corner bit is set when that world cell's biome is in the biome's
   **fill set** — the biome itself plus every biome that sits on it. `WHITE` (which sits on
   grass) therefore counts as grass on the grass layer; `DIRT` never does, which is why the
   dirt layer shows through at the edges.
3. `NEIGHBOR_TO_ATLAS[mask]` maps the 15 non-zero masks to atlas coordinates. Mask `0` means
   "no part of this biome here" and the tier is skipped.
4. `mask == 0b1111` means fully covered: the layers below are erased for that display cell.

## Biome blocks and tiers

Every biome owns a 4-row block of the atlas (`BLOCK_HEIGHT = 4`); the mask's atlas coordinate
is offset by `block * BLOCK_HEIGHT`, so one 15-tile mask table serves every biome.

Tiers come from the **base chain** in `BIOMES`:

```gdscript
const BIOMES := {
	BiomeData.Biome.GRASS: {"block": 0, "base": BiomeData.Biome.DIRT},
	BiomeData.Biome.WHITE: {"block": 1, "base": BiomeData.Biome.GRASS},
	BiomeData.Biome.RED:   {"block": 2, "base": BiomeData.Biome.GRASS},
}
```

`DIRT` is the root: `WHITE` sits on `GRASS` (tier 2), `GRASS` sits on `DIRT` (tier 1), and
anything not covered falls through to the tier-0 dirt fill. Each tier gets its own
`TileMapLayer`, added in tier order so higher tiers draw on top.

Adding a biome is therefore two edits — the enum in `biome_data.gd` and one entry in `BIOMES`.
The tables in `_ready()` (`_tier_biomes`, `_fill`) are derived from that chain.

## Public API

```gdscript
func render_world(world: Dictionary) -> void      # clear every layer, draw all cells
func update_cells(world_cells: Array) -> void     # redraw around these world cells only
```

- `world` maps `Vector2i` world cells to `BiomeData.Biome`; a missing cell is `DIRT`.
- `render_world` clears the layers and redraws; `update_cells` is the chunk/edit path and only
  expands the given cells to their four display cells.
- Both are deliberately untyped at the boundary so generation code stays simple; internal
  state (`_world`, `_fill`, `_tier_biomes`) is tight.

## Invariants worth preserving

- **One mask table for all biomes.** Do not add per-biome atlas lookups; the block offset is
  what keeps the art manageable (15 tiles per biome instead of 47).
- **The base chain must terminate at `DIRT`.** `_build_biome_tables()` walks it to compute
  tiers and fill sets; a cycle or a missing base hangs or crashes the build.
- **Layer order is draw order.** `add_child` in tier order, never re-order at runtime.
- **Mask 0 is not a tile.** It means "this biome is absent here", so the lower tier shows.
- **The layer is offset by half a tile** (`-tile_set.tile_size / 2`), which is what makes
  display cells land on world-cell corners. Any entity placed by coordinate must use the same
  convention.

## Gotchas

- The derived tables are built once in `_ready()`. Changing `BIOMES` at runtime has no effect.
- Tile art must follow the block layout: biome `n` occupies atlas rows `n*4 .. n*4+3`, with the
  15 masks in the positions `NEIGHBOR_TO_ATLAS` expects. A repainted tilesheet means matching
  that layout, not just prettier tiles.
- `update_cells` is a redraw path, not a bulk builder: it touches up to four display cells per
  input cell, and each display cell may write to several tiers. For a fresh chunk call
  `render_world`-style painting per chunk layer rather than passing thousands of cells.
- Cells are `Vector2i` in world units. Convert mouse or entity positions with
  `local_to_map(to_local(pos))` on the layer, never by dividing pixels by hand.

See also: [[index]], [[world-generation]].
