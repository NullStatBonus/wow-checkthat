## Context
Era already records an index. Legacy argument metadata distinguishes player and pet. Reset and reload had different cleanup lists.

## Goals
Keep request targets observable while preventing stale evidence.

## Decisions
Keep Era's numeric field. On Forever require a known specialization and an explicit boolean. Clear the same top-level request fields for both lifecycle paths.

## Risks
Client-side request evidence cannot prove a specialization change.

## Non-Goals
Actual unlearning and server behavior remain outside the trace under #547.
