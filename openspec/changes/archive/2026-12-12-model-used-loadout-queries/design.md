## Context

Both client snapshots expose APIs whose answers change during a session.

## Goals / Non-Goals

Cover used calls in #575, #576, #577 and #578. Server verification stays outside these offline tests.

## Decisions

Resolve matching equipped slots first, then consume each remaining physical item at most once. Use the same resolution for location, lock and inventory counts. Save a copy of the ignored slots.

## Risks / Trade-offs

Packing constants come from client UI source. Item identity falls back to item ID when no per-instance data exists.
