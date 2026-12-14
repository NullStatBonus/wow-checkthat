## Context
Existing models supply panel data.
## Goals
Preserve identity across list changes and respect client distinctions.
## Decisions
Resolve Era slots against current rows. Keep Forever panel requests in Blizzard Lua.
## Risks
Auction settlement and notification timing remain simulated.
## Non-Goals
Further API coverage stays under #547 and bootstrap work under #753.
