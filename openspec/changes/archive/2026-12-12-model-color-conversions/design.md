## Context

The client color mixin delegates to C_ColorUtil. Both clients specify achromatic hue −1 and force text alpha to 255.

## Goals / Non-Goals

Support normalized RGB and preserve alpha for HSL reads. Restricted values and unsupported inputs remain outside this measurement (#548).

## Decisions

Share the measured text formatting implementation. Use six hue sectors in degrees. Record fixed samples without player data.

## Risks / Trade-offs

The hue scale needs confirmation in both clients. Round trips test mathematical consistency, not game accuracy.
