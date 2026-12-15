## Context
Both clients ship store wrappers that communicate by frame attributes. Era auction UI reads a sell slot and posts one or more stacks.

## Goals
Run the client wrappers and support observable posting transitions offline.

## Decisions
Use the source action handler with private frames. Keep product requests at the attribute boundary. Associate an auction sale with its source bag item and apply fixture costs to each completed stack. Preserve camera zoom and view selection on recentering.

## Risks
Live camera angles, server acceptance, native fees and stack timing remain unmeasured.

## Non-Goals
No checkout, external service or live posting. Additional providers and event delivery stay in #547 and #545.
