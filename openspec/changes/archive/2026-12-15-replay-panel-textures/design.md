## Context
The census lists layout names without complete piece data. Blizzard Lua supplies both the definitions and the layout function.

## Goals
Keep packaged definitions current without duplicating the layout registry by hand.

## Decisions
Execute only the reviewed layout files during extraction. Fill absent fields with independent copies. Preserve the source function when available.

## Risks
The observations cover fresh frames without texture kits. They establish piece creation and errors, with pixel placement outside scope.

## Non-Goals
No rendering or new live probes (#494).
