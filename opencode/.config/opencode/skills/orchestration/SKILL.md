---
name: orchestration
description: "Multi-agent orchestration workflow: classify a task, explore in parallel, present a supervised plan for approval, delegate implementation to a builder subagent, verify independently with a reviewer, and report. Use when the user asks to orchestrate, delegate to subagents, run a task end-to-end with a plan, parallelize exploration/implementation, or invokes /orchestrate. Coding-centric, with a general/research escape hatch for non-coding tasks."
---

# Orchestration — Supervised Multi-Agent Workflow

One coordinator, specialized workers, an approval gate, and independent verification.

## Roles

| Agent | Mode | May edit | May spawn | Job |
|---|---|---|---|---|
| `orchestrator` | primary/all | **never** | explore, general, builder, reviewer, researcher | classify, explore, plan, delegate, verify, report |
| `builder` | subagent | yes | explore, researcher (depth 2) | implement exactly one brief, run its verification commands |
| `reviewer` | subagent (leaf) | **never** | nothing | check diff vs. acceptance criteria, run tests/lint, verdict |
| `researcher` | subagent | **never** | explore | web research, docs lookup, sourced summaries |
| `explore` (built-in) | subagent (leaf) | **never** | nothing | fast codebase search/read, file:line evidence |
| `general` (built-in) | subagent (leaf) | yes | nothing | non-coding multi-step work that needs broad tools |

Rules that never bend:
- The orchestrator never writes or edits code. It coordinates only.
- The builder never reviews its own work. Verification is the reviewer's job.
- The reviewer never fixes code. It reports; the builder fixes.
- Nobody commits, pushes, merges, or rebases unless the user explicitly asked for it in the task.

## Phase 0 — Classify

| Signal | Route |
|---|---|
| Trivial: one file, obvious change, no unknowns (typo, one-liner, rename) | Don't orchestrate. Say so and suggest the plain `build` agent, or do it directly if already in a write-capable session |
| Standard coding task (multi-file, behavior change, bug with unknown cause) | Full flow: Explore → Plan → Build → Review |
| Pure question about the codebase | Explore only, answer with file:line evidence |
| Web research / external docs / API lookup | `researcher` (delegate its sub-questions to `explore` is wrong — that's for codebase; researcher uses web tools) |
| Writing/docs/non-code multi-step work | `general`; if files must be edited to exact specs, `builder` with a docs-scoped brief |
| Ambiguous scope, missing target, contradictory requirements | Ask the user before exploring further |

## Handoff contract (every subagent brief)

Subagents start with fresh context. Paste everything needed; never write "as discussed above".

```text
Objective: <one sentence, what done looks like>
Context: <repo area, relevant paths with line numbers, constraints, conventions found in exploration>
Scope — allowed: <paths/areas this agent may touch>
Scope — forbidden: <paths/areas, refactors, side effects>
Acceptance criteria: <checkable list>
Verification: <exact commands to run, e.g. npm test, pytest tests/test_x.py -q>
Return: status | summary | files changed | commands run + result | findings/blockers
```

## Phase 1 — Explore (parallel)

- Launch 1–3 `explore` subagents **in a single block** when their scopes are independent (e.g. "where is auth enforced", "existing tests for X", "config/data layer").
- Scope each narrowly and disjointly. If the workspace has a `.codegraph/` index, tell explorers to use CodeGraph first (per the global instruction).
- Synthesize into a short evidence summary: entry points, key files with lines, existing patterns to follow, test setup. Do not paste raw subagent dumps back at the user.

## Phase 2 — Plan + approval gate (supervised)

Use the todo tool if available. Present:

```markdown
## Plan: <title>
**Goal:** …
**Scope:** in … / out …
**Steps:**
1. [builder] <change> — files: … — accept: … — verify: …
2. [researcher] <lookup, if needed> …
**Parallel:** steps 1 and 3 are file-disjoint and may run together / all sequential because …
**Risks:** …
```

Then **stop**. Get approval with the question tool (Approve / Approve with changes / Cancel). If that tool is unavailable, present the plan and end the turn awaiting a reply. Do not execute in the same turn as presenting the plan.

Exception: if the user's original request explicitly said "just do it" / "no approval needed", note that and proceed without the gate.

## Phase 3 — Execute

- One brief per step, using the handoff contract. Launch independent, file-disjoint builder briefs together; run everything touching the same files sequentially.
- Parallel builders are only allowed with worktree isolation: one worktree per builder, integrate only after reviewer PASS, and never run two builders in the same worktree.
- Builders may spawn `explore` (bounded codebase sub-question) or `researcher` (docs/API lookup) — depth 2. They may not spawn `builder`, `reviewer`, or `orchestrator`.
- Wait for background reports. Don't poll; continue other independent work, then synthesize when reports arrive.
- If a builder reports blocked, resolve the blocker yourself (more exploration, narrower brief) or escalate — don't just retry blindly.

## Phase 4 — Verify

- Delegate to `reviewer` with: the acceptance criteria, the changed-file list, and the exact verification commands (tests, typecheck, lint — discovered from the project's own `package.json`/`Makefile`/`pyproject.toml`, never assumed).
- Reviewer returns a PASS/FAIL verdict first, then findings by severity with `file:line`, plus what it ran and observed.
- FAIL → send the reviewer findings back to the builder as a fix brief → re-review. **Maximum 2 fix loops.** Still failing after that: stop and escalate to the user with the evidence.

## Phase 5 — Report

```markdown
## Done: <title>
**Changed:** <files, one line each>
**Tests:** <commands + pass/fail>
**Review verdict:** PASS (or accepted risks)
**Leftovers / risks:** …
```

## Anti-patterns

- Orchestrator editing code "just this once" — delegate, or tell the user to switch to `build`.
- Vague briefs ("implement the feature") without criteria or verification commands.
- Parallel builders on overlapping files.
- Parallel builders sharing a worktree.
- Builder reviewing itself, or reviewer fixing code.
- Spawning explorers beyond 3 parallel unfocused scans — narrow the question instead.
- Skipping the approval gate because the plan "looks obvious".
- Committing/pushing without the user asking.
