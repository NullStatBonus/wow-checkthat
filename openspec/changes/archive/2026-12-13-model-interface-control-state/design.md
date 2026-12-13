## Context

The client trees share many callbacks but differ in frame children and visibility. Currency code writes to the panel registry during load.

## Goals / Non-Goals

Preserve state and callback order, including missing or partial local source. Native text fitting, full target frame startup, Era aura layout, live delivery and server transfers remain outside this change (#547, #585, #598, #623, #631, #730, #732).

## Decisions

Fill census placeholders using client-specific controls. Resolve inherited callbacks from verified method identities. Isolate currency panel registration and suppress duplicate mail interaction setup. Reuse the frame clock for swing progress.

## Risks / Trade-offs

A shared implementation affects many controls. Compare both profiles and exercise concrete frames, including disabled controls, expired timers and partial source.
