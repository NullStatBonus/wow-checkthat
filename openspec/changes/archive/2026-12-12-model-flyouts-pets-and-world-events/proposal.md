## Why

Forever returned a flyout count, pet order state and invasion availability that the simulator could not reproduce. Both clients lacked stable transitions, summon replies and resurrection choices.

## What Changes

- Share configured flyout records and spell overrides between legacy and structured APIs.
- Connect pet commands, stable storage, active units and the cursor.
- Resolve map pins, summon prompts, graveyards and resurrection options from fixtures.

## Capabilities

### Modified Capabilities

- `offline-entry-runner` gains level 9 spell, pet and world state transitions.

## Impact

Offline simulation, fixtures, tests and author guidance. No player addon code.
