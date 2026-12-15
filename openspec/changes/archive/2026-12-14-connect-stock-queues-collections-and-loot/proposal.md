## Why
Addon scenarios miss queue and collection callbacks, world loot details and asynchronous lock replies.

## What Changes
Resolve more stock UI definitions. Connect protocol, loot, group lock and faction data to existing fixtures.

## Capabilities
### Modified Capabilities
- `offline-entry-runner` consumes local queue, template, collection and weekly reward helpers and supplies missing client data.
- `scenario-coverage` observes lock replies, loot updates and renown transitions.

## Impact
Level 9 source loading, character and interaction providers, tests and author guidance change.
