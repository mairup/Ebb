---
name: create-plan
description: "Use when asked for a concise implementation plan."
license: MIT
metadata:
  author: Mai Rupnik, Hermes Agent
  tags: planning, implementation, review
---

# Create Plan

## Goal

Produce one clear, actionable plan from the user's request and the available project context.

This skill is for planning only. Stay read-only unless the user separately asks for implementation.

## Inputs

Collect the smallest useful context:

- user's requested outcome
- repository or artifact path, if relevant
- current constraints from README, docs, existing code, or prior decisions
- known deadline, risk tolerance, or delivery format, if provided

If the task depends on current repository facts, inspect the likely files first. Prefer `README.md`, `docs/`, `todo.md`, package or build files, and the modules most likely to change.

## Process

1. Identify the real objective in one sentence.
2. Check the existing structure before proposing changes.
3. Separate confirmed facts from assumptions.
4. Ask at most two short questions only when planning would be risky without the answer.
5. Choose the smallest plan that can deliver the requested outcome.
6. Order the plan from discovery to change design, implementation, validation, and rollout.
7. Include explicit validation steps.
8. Surface edge cases, migration risk, data risk, or user-decision points.

## Output Format

Use this format unless the user gives a different template:

```markdown
# Plan

<1-3 sentences describing what will be done, why, and the approach.>

## Scope
- In:
- Out:

## Action Items
[ ] <Step 1>
[ ] <Step 2>
[ ] <Step 3>
[ ] <Step 4>
[ ] <Step 5>
[ ] <Step 6>

## Open Questions
- <Question 1>
- <Question 2>
```

## Plan Quality Rules

- Make action items concrete, ordered, and verb-first.
- Mention likely files, modules, commands, or docs when useful.
- Keep the checklist short by default: 6-10 items.
- Include at least one validation item.
- Include risk or edge-case review when the change touches shared behavior, data, permissions, release flow, or user-facing output.
- Label assumptions instead of hiding them.

## Acceptance tests must run where they will be run

A plan whose validation can only pass on the machine it was written on is not finished. For every
acceptance criterion, name the host that executes it and confirm the precondition exists **there**:

- device access (permissions, exclusive port, driver), tool version, and any file whose paths were
  generated for a different directory layout;
- network reachability, if the validation needs to clone, install, or sync;
- state the plan itself changes (a boot parameter, a service, a partition) — say how to get back.

Also total the estimates against the deadline before handing the plan over. A set of individually
reasonable task budgets can still overshoot the window, and that is a plan defect to report, not a detail
to discover at the bench.

## Reviewing a plan you did not write

Read it as a claim set, not as instructions: for each factual statement, run the check that would falsify it
(the tool's reported core count vs "4 cores", the file's actual size vs a quoted size, the tool's actual behaviour vs the documented
command). Report in one pass: what verified, what is wrong, and what the plan silently assumes. Prioritise the
gaps by whether they cost minutes tonight or an hour at the run — and say which one to drop if the schedule is
tight, rather than leaving the reader to arbitrate.

## Boundaries

- Do not write or edit project files while using this skill.
- Do not produce code snippets unless the user asked for design details that require them.
- Do not create a vague task list such as "update backend" or "improve frontend".
- Do not plan broad refactors unless they directly support the user's requested outcome.
- If the user is clearly asking for implementation, do not stop at a plan; implement instead unless they explicitly requested planning first.
