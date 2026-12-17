## Context
The UI distinguishes player countdowns, battleground timers and arena visibility.

## Goals
Deliver changes only when state transitions. Keep duel data attached to the pending request.

## Decisions
Compare countdown deadlines against game time. Keep arena visibility independent of specialization. Sort a view of scoreboard records and retain faction filtering. Read sound kit counts from explicit fixtures.

## Risks
Score direction, honor defaults and pet transitions have no live measurements.

## Non-Goals
Live calibration and unsupported quest sound semantics remain under #547.
