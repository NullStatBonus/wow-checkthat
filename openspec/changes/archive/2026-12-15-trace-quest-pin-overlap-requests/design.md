## Context
Both client snapshots list the setters. Legacy signatures supply one index each.

## Goals
Distinguish the two requests and preserve repeated calls.

## Decisions
Opt in through quest fixtures. Reuse the transient request cleanup on reset and reload.

## Risks
Nonnegative integer indices are a fixture convention. Unmatched calls retain empty-call reporting.

## Non-Goals
Client acceptance, geometry and visual verification remain outside this trace (#547).
