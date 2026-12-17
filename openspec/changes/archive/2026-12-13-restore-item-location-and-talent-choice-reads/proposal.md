## Why

The GUID refactor left two location predicates calling a record helper with the old arguments. Packaged talent choices also lack their large circle artwork.

## What Changes

Resolve the current bag item through shared item ID and link queries. Supply missing stock choice art fields only when absent. Check both runner modes.

## Capabilities

### Modified Capabilities

- `offline-entry-runner` preserves location and choice display behavior.

## Impact

Simulator repairs only. Refs #578, #619, #702, #845.
