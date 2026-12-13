## Why

Used APIs in the #574 inventories still return fixed results. Equipment set counts can reuse one item twice.

## What Changes

Resolve used equipment, action bar, item and PvP queries against current state.

## Capabilities

### Modified Capabilities

- `offline-entry-runner` models additional state-dependent queries at level 9.

## Impact

Simulator, focused tests and contracts only.
