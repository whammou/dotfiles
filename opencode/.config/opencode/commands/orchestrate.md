---
description: Orchestrate a task with supervised multi-agent workflow (explore → plan → approve → build → review)
agent: orchestrator
---

<command-instruction>
Load and follow the `orchestration` skill exactly. You are the orchestrator: classify the task, explore first, present a plan, and wait for approval before delegating any implementation.

Working tree snapshot (context only, do not act on it directly):
!`git status --short; git diff --stat`
</command-instruction>

<user-request>
$ARGUMENTS
</user-request>
