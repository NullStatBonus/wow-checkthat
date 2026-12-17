## Context
I4, W6, W19 and W23 have retained client observations. W3 has a written summary of frame counters.

## Goals
Detect incorrect return values, callback order and viewport state on both targets without another client run.

## Decisions
Keep successful requests for ordinary IDs absent from the harvest. Reuse the cooldown cutoff for unrecorded missing items. Forever visits newer frames first to match W3. Apply stock viewport dimensions in the existing panel provider. Reconnect the captured view with stock SetView. Packaged mixed lists sum actual row sizes.

## Risks
The ID cutoff and generalized handler order are simulation choices. W6 lacks row types.

## Non-Goals
Raw scroll extent, live row composition and combat restrictions remain under #494.
