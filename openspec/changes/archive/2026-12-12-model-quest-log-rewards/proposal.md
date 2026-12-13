## Why

Reward APIs return fixed answers despite populated state. A module compilation failure can silently disable these models (#549, #550).

## What Changes

Read reward and watch data from the quest log, validate reward choices, preserve selection during removal and require simulator modules to load.

## Capabilities

### Modified Capabilities

- `offline-entry-runner` – quest log state and model load errors.

## Impact

Level 9 quest behavior and offline module diagnostics. No game addon changes.
