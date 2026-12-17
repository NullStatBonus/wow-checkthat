## Context
The Era quest data provider reads map pins on QUEST_POI_UPDATE. EngravingInfoDocumentation associates RUNE_UPDATED only with engraving.

## Goals
Reuse actual state transitions and keep disabled events visible in raw totals.

## Decisions
Use the existing cache refresh and quest event path. Use the host signed remainder for integer bit.mod. Resolve inspected arena results from explicit fixture records. Apply the current exact-build feature check to engraving.

## Risks
Offline callback timing and arena results are fixture assumptions.

## Non-Goals
No live matchmaking or engraving activation. Unobserved behavior remains under #545 and #547.
