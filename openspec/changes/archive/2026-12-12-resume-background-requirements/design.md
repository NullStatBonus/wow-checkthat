## Context

The timer looked only for an existing attempt. A skipped prerequisite left no attempt to poll.

## Goals / Non-Goals

Observe eligible background actions without requiring card navigation. Keep automatic input out of the runner.

## Decisions

Check pending watchers before looking up their plan steps. Start each attempt at the first eligible poll. Preserve the run snapshot for run-scoped evidence. Share captures during a poll until a step supplies another capture. Preserve the unpublished version as requested.

## Risks / Trade-offs

An event before the first eligible poll cannot establish an attempt-scoped result. A blocked step that never opens has no attempt to export. Its final verdict is unverified. A character exclusion stays inapplicable.
