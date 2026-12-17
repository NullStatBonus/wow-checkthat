## Context
Both stock clients use the first lock row for self. The C_LFGInfo lock list contains local locks.

## Goals / Non-Goals
Keep party restrictions separate from local eligibility. Live matchmaking remains outside this simulation.

## Decisions
Use the existing group roster, dungeon records and role check slots. Return copies of reason records and distinct IDs for invite tooltips. Share role check events and queries across clients.

## Risks / Trade-offs
The stock queue logic informs invite aggregation. Native behavior for empty selections and duplicate reasons remains unmeasured.
