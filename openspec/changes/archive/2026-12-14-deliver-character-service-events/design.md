## Context
Pinned Blizzard handlers consume identity, subscription and state changes. Existing fixture areas provide the required state.

## Goals
Make callbacks observable through addon actions and snapshots with stable identities.

## Decisions
Cancel stale inspection requests on the next tick. Preserve group IDs on invitation acceptance. Separate travel from login and reload. Order action updates by slot. Reuse guild rank helpers and localized templates.

## Risks
Pet and travel timing, guild demotion rank and Era exact-health defaults are modeled assumptions.

## Non-Goals
Additional live measurements and disabled reward paths remain outside this batch under #545 and #547.
