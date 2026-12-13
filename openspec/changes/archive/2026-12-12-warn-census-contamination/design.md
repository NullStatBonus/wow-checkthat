## Context

The slice builder checks loaded companions only after the player saves the result.

## Goals / Non-Goals

Expose the same condition immediately. Preserve diagnostic use.

## Decisions

Use the adapter list before scheduling and the existing final snapshot at completion. Keep names out of chat and logs. Retain the current unpublished build version at the author's request.

## Risks / Trade-offs

A late load can change the result. The final warning uses the saved list.
