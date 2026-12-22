## Context

A test can pass with an unreachable control. Record actual level 9 widget state on request.

## Goals / Non-Goals

Add opt-in capture, timeline playback and local art support to the toolkit. Leave standard ct test runs independent of visual tools. Native game rendering and server authorization remain in-game checks.

## Decisions

At assertions, named captures and virtual intervals, record deterministic scenes, flag missing geometry and retain client identity. Keep local art private. Use the same versioned scene data for playback, automated checks and live updates.

## Risks / Trade-offs

Model gaps can mislead reviewers. Surface unresolved geometry, fallback art and font estimates in the viewer. Keep visual artifacts private.
