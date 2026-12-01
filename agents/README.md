# agents — shared agent material

Everything an agent needs for this repository, in one visible folder. Nothing here belongs in a
dot-folder: dot-folders stay private and gitignored in this project, so shared material lives in
`agents/` and is committed like any other source.

```
agents/
  skills/<name>/SKILL.md   one skill per concern, Agent Skills format
  wiki/                    reusable reference notes, open index.md first
```

The repo-root `AGENTS.md` is the entry point: it names every skill, says when to read it, and
points at the wiki. Agents that scan a project for `SKILL.md` files find them under
`agents/skills/` without any extra configuration; agents that only look at one hard-coded skills
path get there through that root guide.

## Shared here, private per machine

`agents/` is shared and committed. A machine may also keep a local `.agents/skills/` folder in
the checkout — same layout, but gitignored, for skills that only make sense on that machine
(personal paths, private tooling). Nothing from there is ever committed, and nothing shared is
ever duplicated into it.

Some agents only discover a project's `.agents/skills/` (Hermes Agent, and the native
Antigravity/`.agents` convention). Where that matters, link the shared set in once — a symlink,
not a copy:

```bash
mkdir -p .agents/skills
ln -s ../../agents/skills .agents/skills/shared
```

## Rules for these skills

- Portable: OS- and agent-agnostic. No hostnames, private paths, personal
  credentials, or agent-specific tool names — describe the capability, then name the tool only as
  a per-agent example.
- Keep game-specific data out: skills and wiki pages hold reusable advice, engine gotchas, and
  vetted references, not summaries of mutable game scripts or scenes.
- Frontmatter is restricted to the spec fields (`name`, `description`, `license`, `metadata`);
  loaders that validate strictly reject unknown top-level keys.
- One skill per concern, matching folder name. Supporting files (references, templates, scripts)
  live inside the skill folder.

## Adding a skill

1. Create `agents/skills/<name>/SKILL.md` with frontmatter `name`, `description`, `license`.
2. Add a row for it to the skills table in `AGENTS.md`.

Vendored skills keep their upstream `license` and a `metadata.source` line; adapt only the
parts that do not survive the move (verification commands, references to skills this repo does
not carry).

## Wiki

Reusable reference material (engine pitfalls, vetted sources) lives in `agents/wiki/` as plain
Markdown with an `index.md` — same discovery rules as skills, but for reading rather than doing.
No build step, no server.
