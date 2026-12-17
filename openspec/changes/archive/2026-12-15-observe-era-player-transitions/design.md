## Context
Era supplies listener payloads without matching honor XP or glide readers.
## Goals
Report changes only from supplied state for the same player.
## Decisions
Require eligible neutral state before faction selection and enabled honor for XP. Compare complete, consistent glide pairs.
## Risks
Trigger conditions are simulated. Live timing is unknown.
## Non-Goals
No new flight or faction controls, honor level inference (#545), or unrelated player callback changes (#862).
