## Context
Both censuses list the predicate and expose visibility methods on regions. No direct result is available.

## Goals
Separate widget type from current visibility. Never call an addon-supplied predicate or table fallback.

## Decisions
Use the existing widget ownership predicate, private harness state and the built-in type hierarchy. Exclude objects without a concrete kind.

## Risks
The native boundary is unmeasured. Chosen reporting prevents HIGH confidence.

## Non-Goals
Pixel rendering and the animation group identity bug (#871) remain separate from this predicate. Live calibration remains under #547.
