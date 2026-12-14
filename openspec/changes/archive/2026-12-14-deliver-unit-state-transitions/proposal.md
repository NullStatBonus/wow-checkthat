## Why
Unit handlers missed changes to player health, resources and vehicles. Replacing an active cast restarted the bar during a delay.

## What Changes
Deliver supported unit changes and exercise them in the listening fixture on both clients.

## Capabilities
### Modified Capabilities
- `offline-entry-runner` delivers supported player and cast transitions.
- `scenario-coverage` observes the resulting callbacks.

## Impact
Level 9 state, tests, coverage reporting and integration guidance.
