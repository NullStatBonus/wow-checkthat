## Why

Addons cannot inspect the same dependency graph the loader uses. Some input, travel and inventory queries ignore current state.

## What Changes

Connect level 9 loader queries to TOCs and load errors. Add profiler fixtures and stateful responses for travel, controls and equipment.

## Capabilities

### Modified Capabilities

- `offline-entry-runner`: Resolve queries against the active addon list and character state.

## Impact

Offline harness, entry runner and targeted tests.
