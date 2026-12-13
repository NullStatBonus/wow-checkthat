## Context

Both client sources read six item fields. Explicit reward IDs and log indices can collide. The existing harness can silently leave stubs installed after a module compiler error.

## Goals / Non-Goals

Cover quest reads and watch transitions. Turn-in inventory and XP accounting remain separate (#551). Timed watches and sorting are outside these reads (#549).

## Decisions

Keep index and ID selection separate. Prefer the selected index when both exist. Resolve explicit IDs independently. Use one removal helper to update selection and pending abandonment indices. Fail at module load while preserving optional data paths.

## Risks / Trade-offs

Watch ordering follows log order. Exact item field availability varies by client.
