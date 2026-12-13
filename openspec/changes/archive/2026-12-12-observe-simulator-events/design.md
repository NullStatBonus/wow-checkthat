## Context

A catalog lists valid names. The level 9 runner can exercise actual handler dispatch.

## Goals / Non-Goals

Measure callback receipt for deterministic scenarios. Live payload and order calibration remain separate (#494).

## Decisions

Run a listener in its own runner process. Record callbacks after each action and keep the previous namespace across reload for logout. Aggregate distinct used names by family weight. Keep static coverage separate.

## Risks / Trade-offs

Missing observations can indicate gaps in the workload. Report them as unobserved. Reject failed probe runs before writing a new report.
