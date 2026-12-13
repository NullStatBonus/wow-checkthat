## Why

Addon handlers can reach inert UI helpers or lose their selection before a player replies. This hides defects in offline runs.

## What Changes

- Model shared scroll, chat, action, money and item helpers on each supported surface.
- Carry Forever event data through dialog replies, inventory matches and timeouts.

## Capabilities

### Modified Capabilities

- `offline-entry-runner` models additional UI dependencies at level 9.

## Impact

Changes affect the test harness, fixtures, tests and documentation. No addon or plan format change.
