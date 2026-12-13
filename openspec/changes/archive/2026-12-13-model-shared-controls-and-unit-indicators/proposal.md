## Why

Packaged Level 9 clients expose callable names for controls that fail to update their owners. An addon can silently miss a health warning, stance change, menu response, group search or talent update.

## What Changes

- Model shared callbacks against pinned Era and Forever source.
- Check state transitions in both packaged and source configurations.

## Capabilities

### Modified Capabilities

- `offline-entry-runner` gains shared control behavior.

## Impact

Offline harness, coverage attribution, bundle and tests only.
