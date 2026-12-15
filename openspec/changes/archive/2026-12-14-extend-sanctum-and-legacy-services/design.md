## Context
Both pins expose client methods with different service availability.

## Goals
Exercise documented replies and preserve installed UI ownership.

## Decisions
Use explicit ranks and history snapshots. Match the installed declaration before classifying empty hooks.

## Risks
Fixture timing may differ from native replies. Tests cover stale state and unavailable data.

## Non-Goals
Further event, service and stock loader gaps remain under #545, #547 and #753. No live transactions.
