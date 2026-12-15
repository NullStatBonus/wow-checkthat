## Context
Both SecureTemplates scripts use forceinsecure. Forever ChatConfigFrame supplies event data for previews.

## Goals
Preserve the previous path on callback exit. Format supplied events through Blizzard Lua.

## Decisions
Restore state after protected calls, including error handlers. Keep the preview formatter private and expose only the stock inbound bridge.

## Risks
The loader depends on the pinned formatter boundaries. Missing dependencies must leave the preview unavailable.

## Non-Goals
No protected history retrieval or general native taint tracking. Table restrictions remain under #864 and other gaps under #547.
