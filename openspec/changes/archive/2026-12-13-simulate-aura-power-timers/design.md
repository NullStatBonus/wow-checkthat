## Context

Classic and Mainline UnitPowerBarAlt.lua iterate from index one until no bar ID is returned. Timers are keyed by aura ID.

## Goals / Non-Goals

Connect timer queries and updates to the same timed aura records. Preserve ordinary aura behavior and existing explicit timer texture fixtures. Do not duplicate Blizzard frame logic.

## Decisions

Use an optional positive powerBarID and reuse duration, expires and instanceID. Validate before replacing state. Keep timer order stable and retire all rows at a shared deadline before notifying listeners. Check list identity to ignore stale callbacks. Honor Forever aura restrictions for timer tuples.

## Risks / Trade-offs

Mapping the aura ID to the fixture instance ID and grouping simultaneous expiration events are simulator decisions. The stock manager tests exercise the displayed frame state but cannot verify live timing.
