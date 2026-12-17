# Design

## Context

The evidence review in #974 has one inferred model, one required event trigger and 44 deferred entries. Only a subset has usable readers.

## Goals / Non-Goals

Collect corroboration during ordinary play. Exclude bulk enumeration, kiosk and debug calls, mock resolution (#988), inferred widget effects, unverified signatures and automatic promotion.

## Decisions

Use one bounded opt-in command and the existing event window. Keep an independent revision for observation data under the full client build. Read only selected public numbers and tuple types. Inspect score widgets only on map 529. Compare both teams within one callback. Keep ordinary choices separate from treasure pickers. Leave legacy delivery distinct from modern notifications.

## Risks / Trade-offs

Combat, incomplete widgets, inaccessible values and events that arrive before the UI updates can leave a partial sample. A mismatch warrants review. The game may never send a target event. An incomplete window cannot prove absence.

## Migration Plan

Older saved files have no observation table. Add it only at opt-in. The old probe ignores the new table. Restore the previous probe to roll back.

## Open Questions

Which score response occurs on each pin and which bank notifications arrive naturally remain open in #989.
