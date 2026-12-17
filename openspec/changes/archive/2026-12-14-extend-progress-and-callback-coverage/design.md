## Context
Both source pins expose callback metadata and progress contracts. Neither records live event ordering.

## Goals
Use each pin's callback flags and distinguish physical item progress from fixture replacement.

## Decisions
Format 1 revision 2 adds optional callback flags. Missing flags default to false. Nameplate access uses the existing forbidden frame flag. Client-specific talent, survey, item comparison, archaeology and covenant data use explicit snapshots.

## Risks
Fixtures cannot infer live availability, unlocks or settlement. Preserve the existing API census on both tracks.

## Non-Goals
Remaining callbacks, queries and bootstrap coverage stay under #545, #547 and #753.
