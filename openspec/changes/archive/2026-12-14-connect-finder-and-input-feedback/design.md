## Context
CTProbe reports premade groups on both clients and dungeon finder access on Forever.

## Goals
Distinguish user actions from server responses. Reuse existing state and respect enabled features.

## Decisions
A replacement finder snapshot can specify the result of a pending proposal. Current input drives hotkey events. Temporary CVar removal reveals saved values. Loot snapshots reuse existing slots.

## Risks
Hardware capability, auto-loot reset and callback timing remain inferred.

## Non-Goals
Other APIs and callback families stay in #547 and #545. The existing Forever source menu failure is tracked in #851.
