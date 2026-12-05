---
title: Backlog — reusable agent material
updated: 2026-12-05
tags: [agents, backlog]
---

# Backlog — reusable agent material

Candidates for `agents/`, in the terms this repository settled on: **portable, reusable material
for any agent** — engine reference, procedures, vetted sources. Game state and design snapshots
stay out; they are inspected from the code. Sources for the vendors: [[godot-knowledge-sources]].

Status: `todo` · `vendored` · `skip`. Delete an item that stops fitting instead of greying it out.

## How to judge a candidate

1. **Portable?** Useful in another Godot 4 project, or to an agent with a different toolset. If it
   only makes sense next to `scripts/dual_grid_manager.gd`, it does not belong here.
2. **Not a second ruleset.** A topic skill adds a procedure; a competing core ruleset rewrites
   conventions and contradicts `godot-gdscript`.
3. **Licence stated, version pinned.** Vendored material keeps its licence and `metadata.source`;
   anything written from a model's memory needs an API check against `--doctool` or the docs.
4. **Cheap to carry.** A skill costs a listing line in every session; past ~15, each new one
   competes for attention instead of adding capability.

## A. Vendorable skills

From `gamedev-skills/awesome-gamedev-agent-skills` (Apache-2.0, verified on 4.7.2) unless noted.

| Skill | Adds | Status |
| --- | --- | --- |
| `godot-nodes-scenes` | `.tscn` structure, instancing, unique names, ownership | todo |
| `godot-resources` | `.tres` vs embedded sub-resources, custom `Resource`, duplication | todo |
| `godot-signals-groups` | Decoupled wiring, `call_group`, connection lifetimes | todo |
| `godot-2d-movement` | `CharacterBody2D` patterns, slope and snap handling, camera follow | todo |
| `godot-physics` | Collision layers/masks, `Area2D` vs bodies, physics interpolation | todo |
| `godot-ui-control` | `Control` anchors, containers, themes, focus navigation | todo |
| `godot-gdscript-headless-testing` | Test harness, assertions, exit codes, CI wiring | todo |
| `save-systems` | Serialisation formats, atomic writes, schema migration | todo |
| `game-ai` | State machines, steering, perception loops | todo |
| `godot-genre-survival` (LGPL-3.0) | Mechanics checklist only; bundled `.gd` is LGPL — reference, never copy into the codebase | todo |
| `godot-procedural-generation` (LGPL-3.0) | Concepts for biome and noise layering; same boundary as above | todo |
| `godot-tilemap-mastery` (LGPL-3.0) | Overlaps the vendored `godot-tilemap` — take only if it proves better | skip |

## B. Skills that have to be written

Nothing upstream covers these well, or covers them in the wrong engine version or language.

| Skill | Adds | Status |
| --- | --- | --- |
| `godot-scene-authoring` | Hand-editing `.tscn` safely: `ext_resource` ids, `unique_id`, node paths, when the editor must do it instead. Includes the failure mode of a mis-sized `texture_region_size` — 574 tiles outside the texture, every run | todo |
| `godot-assets-and-atlases` | Sprite sheets and `region_rect`, `AtlasTexture`, `.import`/`.uid` discipline, adding art without invalidating existing regions | todo |
| `godot-headless-verification` | The `--import` → smoke run → `grep SCRIPT ERROR` loop, `--check-only`'s Autoload blind spot, exit-code reality, running it in CI. Currently a section inside `godot-gdscript` | todo |
| `godot-2d-lighting` | `CanvasModulate`, `Light2D`, occlusion, day/night tinting without a 3D node | todo |
| `godot-pathfinding-2d` | `AStarGrid2D` vs `NavigationAgent2D`, solid and disabled-cell traps, weight scales, dynamic obstacles | todo |
| `godot-input-map` | Actions over raw keycodes, gamepad events, remapping UI, deadzones | todo |
| `godot-2d-audio` | Buses, positional playback, ducking, running headless or with no audio device | todo |
| `godot-export-and-ci` | Headless export templates, per-platform artifacts, version stamping | todo |

## C. Wiki references (engine-wide, no project state)

| Page | Adds | Status |
| --- | --- | --- |
| `godot-ecosystem-gaps` | Where no maintained permissive solution exists and what to compose instead — currently a section of the sources page | todo |
| `godot-testing-tools` | gdUnit4 vs GUT, what runs headless, what needs a display, fixture patterns | todo |
| `godot-serialisation-options` | JSON / binary / `ConfigFile` / `ResourceSaver`, plus the safe-loader check for untrusted saves | todo |
| `godot-rendering-2d` | Canvas layers, `z_index` vs `y_sort`, `TileMapLayer` quadrant sizes, what costs draw calls | todo |
| `godot-threading` | `WorkerThreadPool` vs `Thread`, what is thread-safe, `call_deferred` patterns | todo |

## D. Tooling and scaffolding

| Item | Adds | Status |
| --- | --- | --- |
| `agents/scripts/verify-godot.sh` | One portable command: import, smoke run, error grep, non-zero exit, `--project` argument | todo |
| CI template | The same script in a Forgejo/GitHub workflow and in a `pre-push` hook | todo |
| `agents/templates/commit-message.md`, `pr-description.md` | Shape of a commit and a PR, so an outside agent matches this repo | todo |
| `CONTRIBUTING.md` at repo root | Human-facing version of the same rules | todo |
| Godot review checklist | Extend `requesting-code-review` with engine-specific checks (typing at boundaries, seeded RNG, untouched `.uid`) rather than adding a skill | todo |

## E. Deliberately out

- Mega-packs and `--all` installs (`godot-game-dev-studio` and similar): 100+ skills, contradictory
  rulesets, unusable listing budget.
- 3D, C++ GDExtension and Godot 3 material: wrong APIs and unreadable GDScript.
- Live-service docs MCP servers: need network and accounts.
- Game-specific design notes: this repository keeps them out of `agents/` on purpose.
- Machine-specific skills: gitignored `.agents/skills/`, never committed.

## Suggested order

1. `godot-headless-verification` + `verify-godot.sh` — makes every other item checkable.
2. Vendor `godot-nodes-scenes`, `godot-resources`, `godot-signals-groups` — the three that touch
   the files every change touches.
3. `godot-scene-authoring` and `godot-assets-and-atlases` — the hand-written gaps that bite most.
4. `godot-threading` + `godot-pathfinding-2d` — before streaming terrain and enemy AI.
5. Templates and `CONTRIBUTING.md` — whenever an outside agent first works here.
