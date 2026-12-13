## Context

Stage 2 issues #737 and #738 use idle snapshots and both UI source trees.

## Goals / Non-Goals

Verify idle queries and simulate alternate states. Server settlement, automatic mentor eligibility, live inspections and native visuals remain outside this batch under #547.

## Decisions

- Keep money and bag ownership unchanged. Compare offered items against their source before acceptance.
- Read achievement dates in UI consumption order. Ignore queued requests that no longer match the selected unit.
- Separate ping availability from settings and mentorship visibility from enrollment.
- Resolve the indexed tooltip's unit and filter before passing a record to the formatter.

## Risks / Trade-offs

The idle capture cannot validate server timing or alternate states. Tests use explicit inputs for those transitions.
