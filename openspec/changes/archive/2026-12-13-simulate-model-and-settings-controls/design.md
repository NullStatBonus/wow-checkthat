## Context

The two client trees share orbit camera math and settings behavior. Cursor scaling and preview icon fallback vary by track. Several configured source closures capture private registries or run before the character exists.

## Goals / Non-Goals

Simulate observable state in both modes. Native camera rendering and actor playback remain in #643, input timing in #617, layout fidelity in #631, and setting isolation in #562. Track overall inventory in #547.

## Decisions

Sample the cursor after all frame callbacks. Keep camera state local to its owner, derive position from zoom and scene dimensions, and reuse the existing frame and actor models. Link direct and inbound settings to the same registries. Regenerate inherited methods from verified source identities. Keep empty hooks and two standalone loaders with an absent dependency outside behavior counts.

## Risks / Trade-offs

Native event timing and rendered geometry require live evidence. Direct scene button loaders can fail even when the normal XML initialization succeeds. Inventory results show the dependency separately.
