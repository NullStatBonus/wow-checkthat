## Context

Stage 2 (#547) compares the packaged harness with Era and Forever UI source. The client list calls GetAddOnMetadata by index.

## Goals / Non-Goals

Preserve settings and dependency order and exercise UI state changes. Native grouping heuristics and full panel integration remain under #642 and #748. Audio and visual verification remain under #547 and #644.

## Decisions

Reuse existing addon state. Resolve level 9 numeric indices from the current list. Use explicit groups and otherwise the addon name. Traverse required dependencies once in postorder and restore each previous enable state when requested. Keep the list's separate first-dependency check. Use the existing verified inheritance mapping for spell search.

## Risks / Trade-offs

Fixtures exercise controls without the full XML layout. Per-character selection is forwarded to the API, whose simulated enable flags are per addon.
