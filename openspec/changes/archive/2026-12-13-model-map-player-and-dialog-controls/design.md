## Context

Stage 2 inventory (#547) compares shipped helpers with both local UI sources.

## Goals / Non-Goals

Preserve client-specific arguments and control state. Server responses, live playback, full map acquisition and remaining player frame lifecycle work stay under #547, #644, #701 and #747.

## Decisions

Fill generated callbacks only. Create money fields on demand and reuse them on the pooled dialog. Give fields their XML names so Era can look them up. Use Forever sound entries referenced by the combat alert manager.

## Risks / Trade-offs

Fixtures check requests and callbacks. They cannot establish live audio timing or server acceptance.
