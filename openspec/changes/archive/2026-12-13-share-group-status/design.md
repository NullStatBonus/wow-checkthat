## Context

GroupFinder filters the home party and LootHistory checks master looter status.

## Goals / Non-Goals

Keep group queries consistent after selection, promotion and roster replacement. Simultaneous rosters remain outside the current single-group model (#547).

## Decisions

Reuse category matching and the existing GetLootMethod indices. Retain member flags when a fixture omits the loot method.

## Risks / Trade-offs

Party and raid behavior is simulated. CTProbe confirms the solo loot method only.
