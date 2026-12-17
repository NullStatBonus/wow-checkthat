## Context

Stage 2 issues #598 through #601 cover character state shared by multiple APIs.

## Goals / Non-Goals

Preserve identity when a row or unit changes. Server authorization and live timing are outside the fixture.

## Decisions

Keep original quest indices internally and translate visible rows only at API boundaries. Use the existing fixture and event paths.

## Risks / Trade-offs

A hidden quest remains active. Confusing an ID with a row could abandon a different quest.
