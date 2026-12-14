## Why

Optional action bars could trigger layout errors during stock UI startup.

## What Changes

Restore XML startup state and inherited layout checks. Guard Era positioning before layout selection.

## Capabilities

### Modified Capabilities

- offline-entry-runner

## Impact

Level 9 fake client and focused tests for both clients. Refs #808.
