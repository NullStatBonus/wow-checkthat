## Why
The fixture missed high-use encounter, threat, movement and unit state callbacks.

## What Changes
Use existing unit records for boss slots and explicit lifecycle results for encounters. Observe state transitions on both clients.

## Capabilities
### Modified Capabilities
- `offline-entry-runner` supports encounter and world transitions.
- `scenario-coverage` exercises these paths in the current listener run.

## Impact
Level 9 fixtures, tests and documentation.
