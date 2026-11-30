---
name: code-design-style
description: "Use when coding, refactoring, or reviewing code."
version: 3.0.0
author: Hermes Agent
license: MIT
platforms: [linux]
metadata:
  hermes:
    tags: [design, style, review, code, architecture, scripts]
---

# Code Design and Style

## When to Use

- Writing, refactoring, or reviewing code or shell scripts in any language, including delegated worker cards that produce code.
- Drafting `AGENTS.md` files, worker prompts, or task briefs for coding agents.

Paste-ready for worker prompts, `AGENTS.md` files, and task briefs.

## 1. Simplicity Over Cleverness

- **Smallest design that fits:** Solve the stated problem and stop. Do not add speculative layers, extra configuration flags, premature abstractions, or unrequested features.
- **Prefer functional style where idiomatic:** Favor composable data transforms (`filter`, `map`, `reduce`), pure expressions, inline conditionals, and `match`/pattern matching in languages that support them cleanly (as in Toit). Do not fight language ergonomics when syntax adds friction — in GDScript, anonymous functions require explicit `func` and `return`, multi-line method chains need outer parentheses, and `.map()` returns an untyped `Array` (use `.assign()` to populate a typed array, while `.filter()` preserves the element type).
- **One canonical place per concern, zero clutter:** Follow the repository's existing directory layout. Never leave stray top-level folders, duplicate files, nested or vendored copies of repositories, or duplicate documentation pages covering the same topic.
- **Fewer moving parts:** Introduce a new service, container, dependency, or reverse-proxy subdomain only when requested or load-bearing. New network services default to private IP:port; event-driven hooks (inotify, webhooks, SSE) beat polling timers.
- **Understand and document before refactoring:** Map out how an existing system behaves before restructuring it. Keep fleet and deployment changes under deliberate control — automatic updates are acceptable only when gated by validation, pausable per host, and reversible in one command.

## 2. Native Mechanisms and Update-Proof Fixes

- **Must survive updates:** Fixes and integrations must persist across package, OS, and upstream updates (for example, systemd drop-ins or config overlays rather than patching installed trees that updates overwrite).
- **Upstream primitives over custom workarounds:** Prefer native platform, framework, or compositor mechanisms over bespoke detection hacks (for example, native gesture events over custom scroll heuristics, real systemd unit files over transient `systemd-run` units, and upstream conventions in forks so merges stay trivial).
- **Structure-aware parsing over brittle regex:** Never strip comments or mutate structured files (`JSONC`, `YAML`, `TOML`, `HTML`) with naive line regexes that corrupt values such as `https://` URLs. Never regex-classify free-form human text; reserve regex for machine-generated tokens and use real parsers for structured data.

## 3. Honest Naming, Traceable Constants, and Explicit State/Errors

- **Full words, no cryptic abbreviations:** Write identifiers, flags, comments, scripts, and docs so they read top-to-bottom without decoding.
- **Names must match reality:** Identifiers, config keys, and UI labels must describe what actually runs and serves traffic. Delete stale aliases, retired labels, dead code, and obsolete services rather than explaining around them.
- **Every constant needs provenance:** Trace thresholds, sizes, timeouts, and magic numbers in a short comment to their source — specification, measured calculation, or explicit judgment call. Comments explain *why* and provenance, never obvious syntax.
- **Generalize fixes, centralize truth:** When fixing a spot bug or data issue, generalize the rule across the codebase and keep a single source of truth for error or state classification rather than scattering ad-hoc checks.
- **Errors as values at boundaries:** Return explicit result values (such as `Result<T>` / `Ok` / `Err`) for expected operational failures (network drops, upstream errors, missing records) and switch on them exhaustively; reserve exceptions and panics for programmer bugs. Never swallow errors silently.

## 4. Readable Deliverables, Idempotency, and Minimal Diffs

- **Scripts read as documentation:** Order shell and setup scripts as: (1) plain-language header stating what it does, why the mechanism works, scope, `Usage:`, dry-run override, and privileged prerequisites; (2) `set -u` with `${VAR:-}` guards; (3) aligned variable block with provenance comments; (4) numbered `# --- N. ... ---` sections; (5) timestamped progress echoes; (6) explicit `MISSING+=(...)` problem collection instead of `&&`/`||` chains.
- **Idempotency and dry-run safety:** Guard writes and setup steps so running a script twice proves the second pass changes nothing, and support dry-run environment overrides.
- **Service-level toggles over config churn:** Runtime on/off switches act on the running service state (load/unload, start/stop), never by rewriting editor or client configuration files.
- **Minimal diffs and clean git hygiene:** Touch only lines required for the change. Never reformat or reorder untouched lines, never run repo-wide formatters that churn unrelated code, and never hand-edit generated files (change the source and regenerate). Keep one logical change per commit with zero agent self-attribution (`Generated by ...`, `Made with ...`, `@author` agent lines, or `Co-Authored-By:` trailers) anywhere in code, comments, docs, or commits.

## 5. Design Boundaries, Baselines, and Real-Surface Verification

- **The design layer is the product:** Treat raw models, endpoints, and libraries as substrate — engineer the surrounding contract (context assembly, state transitions, diff hunks, recovery paths) explicitly, and load workspace rules (`AGENTS.md`) before writing code.
- **Deterministic baseline before polish:** For generated or visual outputs such as diagrams, compute a deterministic baseline first and verify styled versions against it so nothing is lost.
- **Verify on the real target surface:** Decide the acceptance check before building and run it where it actually ships (live endpoint, release APK, Android emulator — never mocks or dev servers alone, and never the user's personal phone), paired with regression tests mirroring the source tree. Every count, total, or metric in a report must come from tool output, never mental arithmetic.
- **Deployment and review discipline:** New live deployments require a written plan first (host, exact paths/units/ports, reads/writes, verification, rollback) and explicit approval before execution, followed by documentation in the relevant skill; inside an already-approved scope, apply and verify changes directly without re-asking. Production-bound code is reviewed on a capable coding model (`deepseek-flash` or stronger), not small local models.
