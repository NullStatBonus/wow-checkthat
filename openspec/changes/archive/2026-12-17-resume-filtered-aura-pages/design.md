## Decisions
Use the next matching slot as an opaque cursor. Check one match beyond the batch to avoid a redundant page. Keep the existing fixture order. Copy points at the shared AuraData constructor.

## Non-Goals
No claims about native cursor encoding, concurrent aura changes or memory identity.
