## Context
Both event catalogs describe callback arguments. The pinned UI consumes timer, cast and player changes. Era exposes combat log entry readers that Forever lacks.

## Goals
Let addon tests observe callbacks and query the changed state. Preserve existing explicit combat log injection and cast outcomes.

## Decisions
Compare snapshots for state changes and retain action identity for usability checks. Reuse the existing log history and filter implementation. Report only local PvP requests. Reuse bag and equipment lookup for armor preference.

## Risks
The model chooses callback order, local death fields, armor preferences and feedback formatting. These assumptions require live evidence for exact fidelity.

## Non-Goals
Forever combat log visibility, general combat simulation and additional client measurements remain under #545 and #547.
