## Context

Scripted actions alone do not demonstrate that a player can reach a widget.

## Goals / Non-Goals

Pause a running scenario and route authenticated local browser events to the fake client with replay. Native game rendering and server authorization remain in-game checks.

## Decisions

Accept only scoped actions from an authenticated local session and resume the original Lua assertions. Use the same versioned scene data for playback, automated checks and live updates.

## Risks / Trade-offs

Model gaps can mislead reviewers. Surface unresolved geometry, fallback art and font estimates in the viewer. Keep visual artifacts private.
