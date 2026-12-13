## Context

Offline callers can hook a global even when it has no behavior. Counting both paths as modeled overstates confidence.

## Goals / Non-Goals

Use observable state and supplied callbacks. Remaining inventory work belongs to #547. Native rendering, protected actions and missing UI implementations remain outside this change (#741).

## Decisions

Record direct placeholder calls through the existing default path. Allow loaded source to replace empty targets while preserving modeled state. Count tables with defaulted methods as partial. Check shared empty functions and generic widget actions in the probe so the same criteria apply to both sides of a comparison. Keep per-name regression checks.

## Risks / Trade-offs

A legacy source declaration that changes spelling can escape recognition. Current implementations tag empty targets directly. Fixture tests cover legacy and current paths. Layout results depend on supplied frames and settings.
