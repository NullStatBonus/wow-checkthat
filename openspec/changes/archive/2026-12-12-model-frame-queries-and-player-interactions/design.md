## Context

Stage 2 issues #602 through #605 cover queries from the used API inventory.

## Goals / Non-Goals

Read simulator state without sending game input. Live networking, rendering and server timing are outside the change.

## Decisions

Use existing frame storage, the simulated clock and current character records. Keep animation completion callbacks explicit.

## Risks / Trade-offs

Font metrics and frame layout remain approximations. Client-specific state needs live calibration.
