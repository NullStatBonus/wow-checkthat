## Context
Voice IDs are channel-local. Account addon messages use a distinct event signature. Era inspect requests must follow the current unit.

## Goals
Preserve sender identity and expose state before callbacks. Keep profiling deterministic.

## Decisions
Compare matching channel and member IDs. Require local prefix registration. Reuse rank permissions and cancel stale inspection requests. Sum current frame handler samples.

## Risks
Inspection timing, CPU attribution and guild rank results are modeled without live samples.

## Non-Goals
Live calibration and disabled features remain under #547.
