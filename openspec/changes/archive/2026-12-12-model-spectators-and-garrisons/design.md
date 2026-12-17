## Context

Stage 2 issues #675 through #679 target shared APIs and table methods.

## Goals / Non-Goals

Keep spectator and garrison state local. Run popup definitions from the selected client source. Live outcomes, camera physics and rendering stay under #547.

## Decisions

Keep follower database IDs separate from recruited IDs. Use the same follower and mission records for party assignments and building occupancy. Load shared popup definitions before client overrides. During loading, block fallback to existing popup tables for missing definitions so extensions cannot mutate the census.

## Risks / Trade-offs

Local queue events, progression, recruitment and match histories use fixture assumptions. A source-backed method may depend on XML or engine state absent from the fake client.
