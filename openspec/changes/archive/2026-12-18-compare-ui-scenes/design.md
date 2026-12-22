## Context

Changes in layout can escape Lua assertions.

## Goals / Non-Goals

Use optional Playwright for checks, explicit approval and per-client image comparisons. Native game rendering and server authorization remain in-game checks.

## Decisions

Report layout errors, missing references, image differences and incomplete artwork separately. Never update references during a test. Use the same versioned scene data for playback, automated checks and live updates.

## Risks / Trade-offs

Model gaps can mislead reviewers. Surface unresolved geometry, fallback art and font estimates in the viewer. Keep visual artifacts private.
