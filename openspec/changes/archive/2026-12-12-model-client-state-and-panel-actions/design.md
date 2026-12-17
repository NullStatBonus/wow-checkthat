## Context

Use both clients’ generated documentation and UI consumers to identify return shapes and transitions.

## Goals / Non-Goals

Preserve earlier levels and maintain one source of truth per state change. Live timing, native layout and online transactions remain outside the simulator (#626 through #629).

## Decisions

Use active records for lookups and return independent copies for mutable data. Keep simulated order and availability assumptions explicit.

## Risks / Trade-offs

Client-specific UI and server behavior require separate evidence. Returning a record cannot verify the complete game contract.
