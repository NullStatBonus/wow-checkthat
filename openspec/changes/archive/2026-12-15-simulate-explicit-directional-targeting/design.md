## Context
Both pins document facing, optional cone angle and a finish call. No live direction samples establish timing.

## Goals
Filter eligible targets across the angle boundary and keep normal selection history and events.

## Decisions
Store the pending search on the input snapshot. Use full cone width in radians. Reuse nearest selection at finish with current candidates.

## Risks
Native angular conventions, ranking and timing can differ. Require explicit opt-in and keep other calls unresolved.

## Non-Goals
Live input and calibration remain outside the simulation under #547.
