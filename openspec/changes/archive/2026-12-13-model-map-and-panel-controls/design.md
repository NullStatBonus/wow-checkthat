## Context

The clients share control names but differ in resize enforcement, map sizing and cursor updates. Many Forever pins and alerts inherit common methods.

## Goals / Non-Goals

Exercise actual callbacks and preserve the source of each method. Screen layout, rendered transitions and complete PvP reward tooltips need additional evidence. Related work belongs to #547, #503, #560, #701, #744 and #750.

## Decisions

Use client-specific behavior from the corresponding UI source. Fill census placeholders only. Propagate verified method identities to derived controls. Run focused cases with the packaged harness and local source.

## Risks / Trade-offs

Frame doubles isolate control logic but can hide engine timing differences. Keep coverage claims limited to modeled paths. Tests include vetoed callbacks, a disabled resize handle and absent data.
