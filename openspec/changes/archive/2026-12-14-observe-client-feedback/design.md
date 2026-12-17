## Context
Pinned UI consumers use cursor, keyring and clipboard answers. Layout listeners require a snapshot.

## Goals
Expose client feedback and observe callback arguments.

## Decisions
Reuse chat payloads, markup parsing and bag state. Copy layouts before dispatch because the UI mutates the list.

## Risks
Cursor visibility and clipboard byte counts are inferred. Local layout changes assume no reconciliation.

## Non-Goals
Native clipboard permissions and numeric keyring slot mapping remain outside this batch (#547). Track other event paths in #545 and the unrelated PvP fixture failure in #850.
