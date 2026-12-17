## Context
Both clients supplied multiple target scenes, binding profiles and successful spell callbacks.

## Goals
Preserve return counts and verify all available same-build samples without installing a player's bindings as defaults.

## Decisions
Supply binding lists explicitly and resolve the assigned keys. Replay real callback readers with synthetic identifiers. Keep all target observations in the Lua replay, even where the same scene appears twice. Match the two negative asset observations before the game path heuristic.

## Risks
The probe did not record channel or start sequences. File lookups outside the recorded set can still differ from installed game assets.

## Non-Goals
The full game file catalog and additional live scenarios remain outside these recorded comparisons (#494).
