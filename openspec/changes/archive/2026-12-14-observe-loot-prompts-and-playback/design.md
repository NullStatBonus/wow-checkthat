## Context
The pinned client definitions specify event payloads. The harness already tracks loot, interactions, sound handles and performance warnings.

## Goals
Expose observable state changes while retaining existing fixtures and stock UI behavior.

## Decisions
Use opt-in handles for loot snapshots. Keep batch membership after a local choice until the next server snapshot. Use explicit movie and sound transitions. Keep performance submissions local and let Blizzard UI manage duplicate warnings.

## Risks
Live event order and inferred server transitions lack direct captures. Delivery counts cannot verify synchronous timing.

## Non-Goals
Remaining delivery and provider work stays in #545 and #547. Track toy timing in #856.
