## Context

Era displays minutes. Forever uses seconds and a separate hide flag. Shared map templates keep independent lists and can reuse the same quest row across caches.

## Goals / Non-Goals

Cover active map callbacks and stable model state. Leave native camera effects (#643), live timer calibration, rendering (#547) and other pin families (#701) open.

## Decisions

Use the existing fixture clock and preserve missing countdowns. Clear caches on replacement of the affected character data. Keep highlight ownership public across loader modes. Record the exact parent implementation for inherited stable methods and keep stable overrides separate.

## Risks / Trade-offs

Rounding up partial units is an assumption. Tests verify callback state and model selection. They cannot establish native pixel output.
