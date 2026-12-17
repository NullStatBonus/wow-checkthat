## Why

Removing a cast only emits a stop. Addons cannot test different success, failure and interruption paths through a simulated cast transition (#546).

## What Changes

Add an optional level 9 character transition and advertise it in toolkit ctx 8. Model outcomes separately from simple clearing.

## Capabilities

### Modified Capabilities

- `offline-entry-runner` – deliver explicit spellcast outcomes.

## Impact

Offline tools, fixtures and integration contract. Existing character patches and game addons stay compatible.
