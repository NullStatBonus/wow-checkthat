## Why

Packaged clients silently accept incomplete scroll views and skip updates to map layers, widget controls and shared buttons.

## What Changes

- Reproduce required-method failures and managed scrollbar updates.
- Model map layers, pins, widget cooldowns and shared control layout on both clients.

## Capabilities

### Modified Capabilities

- `offline-entry-runner` exercises more Level 9 callbacks.

## Impact

Offline harness, coverage, bundle and focused tests.
