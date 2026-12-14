## Context

Both social time alerts read elapsed seconds. The runner preserves virtual time across UI reloads and dispatches measured login and logout events.

## Goals / Non-Goals

Keep login and world state distinct and make session duration deterministic. Do not simulate a login screen or infer a real session start time.

## Decisions

Retain the virtual origin with the clock on reload. Each group starts a fresh session. Apply world transitions before dispatch to observers and frames, including injected events.

## Risks / Trade-offs

The exact live transition boundaries and session reset behavior are inferred. Document them as simulated. No raw recordings are needed to run these tests.
