## Context
CompactUnitFrame, RolePoll and ArenaUI consume changes to existing fixtures. The combat resource test previously injected a second event.

## Goals
Drive addon listeners through gameplay state and reuse existing widget geometry.

## Decisions
Match members by identity before resolving current roster slots. Combine player combat and combat lockdown. Keep animation state per widget.

## Risks
Native frame timing, geometry and rendering lack live measurements.

## Non-Goals
Keep camera projection and animation time progression open under #547. Remaining event paths stay in #545.
