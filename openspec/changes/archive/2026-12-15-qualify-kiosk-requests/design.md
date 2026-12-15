## Context
The pinned Gamescom handler passes no arguments. Only the Forever census exposes the function.

## Goals
Observe addon intent without enabling features or simulating server consent.

## Decisions
Require a kiosk session and explicit opt-in. Reset the new flag on account replacement. Keep distinct client start signatures.

## Risks
There is no direct response evidence. The request must not count as a confirmed effect.

## Non-Goals
Live kiosk operation and additional unverified methods remain under #547.
