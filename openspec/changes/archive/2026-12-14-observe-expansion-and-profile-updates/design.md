## Context
The generated event manifest records expansion registration without its argument range. The event reference and ExpansionTrial listener supply that range.

## Goals
Derive notifications from changes to fixture state and expose their evidence source.

## Decisions
Keep reviewed ranges in the coverage report only. Match the surface and manifest build and prefer generated ranges. Require two explicit expansion levels and an explicit profile load transition. Reuse the current inspected GUID and configured arena teams.

## Risks
The fifth expansion argument is inferred from a trial ending with an account upgrade. Native timing remains unmeasured.

## Non-Goals
Unrelated unit callbacks on player snapshots are deferred to #862. Live account actions and arena report submission remain outside #545 and #547.
