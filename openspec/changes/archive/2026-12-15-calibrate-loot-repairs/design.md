## Context
I9 captures the loot snapshots and close count. I3 records a total quote and durability per slot.

## Goals
Check the arguments and returns an addon sees on both builds under #494.

## Decisions
Run the trusted probe scene readers on simulated events. Use the player's simulated setting with a one-window override on Forever. A quote is a fixture input in copper. Keep the per-point fallback and report use of its estimated rate.

## Risks
The loot capture does not establish timing or the complete sequence. The Era total does not establish individual item prices.

## Non-Goals
No automatic collection or prediction of server prices.
