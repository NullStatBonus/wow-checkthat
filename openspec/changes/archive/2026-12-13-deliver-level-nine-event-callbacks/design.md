## Context

The generated FrameScript and SimpleFrame APIs supply signatures. Stock Event.lua uses cancellable containers.

## Goals / Non-Goals

Deliver callbacks using the existing event paths. Leave live timing and mixed registration measurements to #763. Keep earlier levels unchanged.

## Decisions

Use the frame event slot to preserve existing unregister and unit filtering. Keep global listeners per client and reuse the private callback registry. Replace listener lists on changes and skip removed entries during dispatch. Count successful addon delivery toward scenario order. Preserve the frame count returned by ctx.fire.

## Risks / Trade-offs

Global listeners run before frames in the simulation. Frame callbacks receive the frame and payload. Live ordering is unverified. Scenario attribution checks the function actually called, so a Blizzard wrapper alone cannot prove addon delivery.
