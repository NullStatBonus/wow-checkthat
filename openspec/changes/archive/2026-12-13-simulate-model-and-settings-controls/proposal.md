## Why

Offline addon tests could lose cursor input, share stale camera state, and miss settings callbacks. Source loading could capture an absent player during startup.

## What Changes

Model scene and edit controls, icon providers, settings registration and frame displacement on both tracks. Identify direct calls with a known absent dependency in the inventory.

## Capabilities

### Modified Capabilities

- `offline-entry-runner` — level 9 input, model scenes, icons and setting state.

## Impact

Simulator, bundle contents, coverage classification, tests and contracts. No shipped addon or plan format change.
