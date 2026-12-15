## Context
Both clients report tooltip lookup completion. Collection and cursor behavior differs across the two source pins.

## Goals
Update listeners after state changes and keep incoming notices distinct from local simulation.

## Decisions
Reuse pending item requests. Compare keyed snapshots and report changes in deterministic order. Use the stock Era bank callback and Forever island queue bootstrap. Keep guild calendar changes out of active scenarios because both client captures disable guild events.

## Risks
Event timing and the nil instance ID are simulated. Incoming loot exercises addon handling only.

## Non-Goals
Remaining notifications, API coverage and bootstrap work continue under #545, #547 and #753.
