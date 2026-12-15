## Context

The client revisions share some callbacks but differ in native calls and enabled services.

## Goals

Reuse Blizzard bootstrap code and make fixture state visible during addon callbacks.

## Decisions

Use the captured dungeon finder flag. Keep confirmation state tied to its original item or prompt. Resolve game messages from each client's own strings.

## Risks

Timing, native eligibility and server acceptance remain unmeasured. Fixtures drive those outcomes.

## Non-Goals

Live delivery timing (#545), project solving and server outcomes (#547), full panel rendering (#753).
