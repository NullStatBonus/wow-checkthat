## Context
Pinned UI scripts transform camera points, allocate font strings and consume character updates.

## Goals
Expose the stock handlers. Keep missing camera data visible in confidence reports. Respect client surfaces.

## Decisions
Use a supplied affine transform and indexed camera poses. Reuse frame creation for Forever options. Read contribution rows and selected talents from character state. Match vignette changes by GUID and coalesce weapon slot changes.

## Risks
Native camera geometry, frame initialization order and callback timing lack live measurements.

## Non-Goals
Additional providers and events remain under #545, #547 and #753. Audio settings callbacks remain under #857.
