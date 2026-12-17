## Context
C7, I15 and U10 include multiple client profiles. Only Forever has M3 and M4 captures.

## Goals
Check recorded results with synthetic inputs and match required groups to their clients.

## Decisions
Keep legacy probe data intact. Check successful rule results, all float answers and invalid arguments. Use the earlier value recording only as a regression baseline for the ambiguous active flags. New M4 captures mark false-preserving reads. Use the native CVar getter for the return count because stock CvarUtil forwards it. Capture chat arrival time before deferred formatting.

## Risks
Profile-specific timestamp and scale choices do not establish defaults. Snapshot aura reads cannot prove incremental event delivery.

## Non-Goals
Current-build evidence for ambiguous game rules remains under #883. Missing map metadata stays under #590. Further live calibration stays under #494.
