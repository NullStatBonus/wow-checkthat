## Context

The two builds expose different entry points. The Forever UI uses processor tables and Era exposes the older item script and player casting functions.

## Goals / Non-Goals

Follow client Lua for item callback ordering and cast delegation. Server-generated item lines and exact visual rendering still require client evidence (#496). Keep the legacy post-call payload compatible.

## Decisions

Use the client surface to select support. Reuse the existing casting clock and state. Dispatch line hooks for fixture data and keep cancellation local to the tooltip or line. Derive independent holdouts from client source (#555).

## Risks / Trade-offs

A census name alone cannot prove behavior. Check a real addon startup in the extracted toolkit and compare the inventories to the same pre-change snapshot.
