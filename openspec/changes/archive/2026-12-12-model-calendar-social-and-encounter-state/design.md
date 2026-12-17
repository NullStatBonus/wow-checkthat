## Context

Stage 2 issues #611 through #614 cover active records and time-dependent queries. The integration check in #616 preserves the single nil for an unknown shortcut.

## Goals / Non-Goals

Share dates and timer state across API families. Leave the existing battlefield status tuple intact until active samples resolve the conflicting source readers in #615.

## Decisions

Use UTC calendar arithmetic and explicit per-day snapshots. Resolve relative month queries against the displayed month. Keep network actions local.

## Risks / Trade-offs

Server timezone and reset policy vary. The fixture controls the weekly boundary.
