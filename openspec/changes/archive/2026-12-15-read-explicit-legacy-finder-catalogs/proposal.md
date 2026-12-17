## Why
Legacy scenario and flex catalog reads ignore explicit dungeon data on both clients.

## What Changes
Model six read-only calls per client from explicit lists and chosen IDs.

## Capabilities
### Modified Capabilities
- `offline-entry-runner` distinguishes absent and empty legacy catalogs.

## Impact
Level 9 group finder fixtures only.
