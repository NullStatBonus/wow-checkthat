## Context

The client trees define UI transitions. Isolated Lua can capture placeholder helpers during load.

## Goals / Non-Goals

Exercise observable state with the active fixture. Rendering, secure placement and native input remain outside these models (#547, #743, #744). Camera and event work remains under #643 and #746.

## Decisions

Prefer installed source for independent methods. Bind live callbacks when a private environment hides fixture changes. Advance flashes with the frame clock. Classify empty hooks separately from substantive methods.

## Risks / Trade-offs

A lookup on a missing XML child can create a guessed key. Check optional tracker callbacks directly and test confidence after reload. Packed settings follow the observed version 2 layout.
