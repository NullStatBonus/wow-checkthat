## Why

Forever loses 16 inherited methods when the cooldown viewer loads before shared settings (#799).

## What Changes

Load shared settings first and test the inherited badge checks.

## Capabilities

### Modified Capabilities

- `offline-entry-runner` uses stock cooldown option mixins in source mode.

## Impact

Level 9 source loader and focused tests only.
