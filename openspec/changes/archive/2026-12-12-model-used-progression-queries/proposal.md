## Why

Used queries in the stage 2 inventory still read fixed values or stale indices.

## What Changes

Resolve progression, pet, spell and finder queries from level 9 state.

## Capabilities

### Modified Capabilities

- `offline-entry-runner` exposes stateful queries on the clients that provide them.

## Impact

Offline models, focused tests and source contracts.
