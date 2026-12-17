## Context
A hook needs a permitted function. Registration alone supplies no evidence about its answers.

## Goals
Identify global and direct table targets per client.

## Decisions
Track global read offsets to ignore shadowed owners. Check function presence and hook restrictions independently of call fidelity.

## Risks
Dynamic keys and aliases can hide targets from static analysis.

## Non-Goals
Broader runtime coverage remains in #547. Hook restrictions are tracked in #876.
