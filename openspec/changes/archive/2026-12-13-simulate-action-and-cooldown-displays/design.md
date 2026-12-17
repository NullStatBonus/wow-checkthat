## Context

The two client inventories contain shared methods as well as overrides. A common name alone cannot establish equivalent behavior.

## Goals / Non-Goals

Preserve state across updates, reset and reuse. Leave native rendering, real event ordering and remaining API gaps to #547, #700 and #702.

## Decisions

Use the client census to select available methods. Use source identity to verify inherited methods. Keep configured implementations when they can access the required state. Use controllable time for cooldowns and transitions.

## Risks / Trade-offs

A simulated texture or timer can verify state changes but cannot prove what the player sees. Compare packaged behavior with local source and report coverage separately.
