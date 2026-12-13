## Context

The packaged client and optional UI source have different access to XML frames and private callbacks.

## Goals / Non-Goals

Exercise state and replies in both modes. Remaining inventory and event work stays in #547 and #748. Pixel layout and native interaction remain outside these models. Related work continues in #743, #716, #703, #604 and #702.

## Decisions

Use the existing character clock and pooled dialogs. Copy prompt data on read and retain reply state per spell. Route callbacks through the active fixture when source code captures private helpers. Use the installed client surface to select supported methods.

## Risks / Trade-offs

Explicit focus and frame updates cannot establish native input ordering. Approximate geometry and bounded sequence layout can miss rendering defects. Track coverage separately from measured behavior.
