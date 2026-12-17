## Why
Four secure-only APIs silently accept ordinary addon calls in the harness. A clean check can miss the resulting compatibility defect.

## What Changes
Record insecure calls and surface them through the level 9 clean check.

## Capabilities
### Modified Capabilities
- `offline-entry-runner` reports secure-only action denials.

## Impact
Both level 9 clients. No game actions or input generation.
