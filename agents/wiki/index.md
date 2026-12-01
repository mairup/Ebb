---
title: Wiki index
updated: 2026-12-01
---

# Ebb wiki

Working notes the agents share while building the game. Plain Markdown in the repository, so
every agent and teammate reads the same text from their own checkout — no server, no account.

| Page | What it covers |
| --- | --- |
| [[world-generation]] | Seed → noise → biome grid → props; determinism, chunk streaming, persistence, validation. |
| [[dual-grid-rendering]] | How `DualGridManager` turns the biome grid into tiles (masks, biome blocks, tiers). |
| [[items-and-inventory]] | `Item` resource shape, icon registry, pickup → hotbar → drop/throw, adding an item. |
| [[player-and-controls]] | Player node tree, movement, animation priorities, the raw-key item controls. |
| [[godot-knowledge-sources]] | Vetted docs pipeline, skill packs, reference codebases, tooling — and what to keep out. |
| [[godot-version-pitfalls]] | 4.3 → 4.7 changes, invented APIs, verification caveats. |

Skills live next door in `agents/skills/` (see `../AGENTS.md` for the table). Use a skill
when the task has a procedure to follow; read a wiki page when you need the design and the
reasoning behind it.
