# Agent skills

Cross-agent skill library for this repository. Each subdirectory holds a `SKILL.md` in the
[Agent Skills](https://agentskills.io) open standard format.

| Agent | Discovery | Notes |
| --- | --- | --- |
| Antigravity (App / CLI / IDE) | `<repo>/.agents/skills/<name>/SKILL.md` | native |
| Gemini CLI | `.agents/skills/` (workspace alias) | native; preferred over `.gemini/skills/` |
| Hermes Agent | `.agents/skills/` | project root must be trusted (`hermes skills trust .`) |
| Claude Code | `AGENTS.md` at the repo root | no native `.agents/skills`; the root guide points here |

## Rules for these skills

- Portable: must work on Linux, macOS, and Windows. No hostnames, private paths, personal
  credentials, or agent-specific tool names — describe the capability, then name the tool only as
  a per-agent example.
- Frontmatter is restricted to the spec fields (`name`, `description`, `license`, `metadata`);
  loaders that validate strictly reject unknown top-level keys.
- One skill per concern, matching folder name. Supporting files (references, templates, scripts)
  live inside the skill folder.

## Adding a skill

1. Create `.agents/skills/<name>/SKILL.md` with frontmatter `name`, `description`, `license`.
2. Add a row for it to the skills table in `AGENTS.md`.
