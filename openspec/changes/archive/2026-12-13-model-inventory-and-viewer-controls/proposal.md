## Why

Missing inventory, character stat, command and cooldown callbacks hide changes to client state. A recycled friend row can cause an invalid lookup.

## What Changes

Model supported UI callbacks, guard empty friend rows and check command results and event timing against client behavior.

## Capabilities

### Modified Capabilities

- `offline-entry-runner` covers additional level 9 callbacks.

## Impact

Harness, inherited method inventory, coverage probe, portable bundle and tests. No changes to plan permissions.
