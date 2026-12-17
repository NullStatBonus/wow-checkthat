## Context
The level 9 entry runner supplies game data. Probe tests omitted it. The pinned Forever handlers resolve stock bootstrap functions in their own environment.

## Goals
Test both client dry runs and keep the same restriction assertions with packaged and pinned UI providers.

## Decisions
Supply game data at the three test sites. Explicitly close Edit Mode for the timeline add and cancel case. Capture the requested addon names at the loader boundary when stock functions run.

## Risks
Observing the request does not verify that a panel loads. Separate bootstrap tests cover that result.

## Non-Goals
Live probe expansion remains quarantined under #844.
