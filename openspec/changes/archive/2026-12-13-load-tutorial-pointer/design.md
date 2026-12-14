## Context

The tutorial manager XML references two scripts omitted by the loader. The census captures the drag icon but omits the movement animation.

## Goals / Non-Goals

Run stock cue logic and test state transitions. Rendering and physical input remain outside the harness.

## Decisions

Reuse the XML templates for pooled pointers and glows. Supply the missing drag translation and preserve each animation’s offsets through group playback. Keep tutorial activation under existing controls.

## Risks / Trade-offs

Changes in the drag XML can invalidate the timing. Tests check the repeat interval, target movement and cancellation during reuse.
