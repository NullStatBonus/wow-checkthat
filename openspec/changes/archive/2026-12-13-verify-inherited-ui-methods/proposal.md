## Why

Derived tables can retain empty methods after their parent has a working packaged model. Copying by method name alone can mask a client override.

## What Changes

- Verify function identity and declarations in each client source sandbox.
- Package build-specific inheritance lists and expose the active provider and parent in the inventory.

## Capabilities

### Modified Capabilities

- `offline-entry-runner` uses verified inherited methods at level 9.

## Impact

Level 9 harness, reference generator, inventory, tests and maintainer documentation. No change to plans or addon files.
