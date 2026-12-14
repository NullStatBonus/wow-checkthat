## Why

The level 9 runner already tracks elapsed time and world events. Placeholders for GetSessionTime and IsPlayerInWorld hide lifecycle bugs (#805).

## What Changes

Use the virtual session clock and update world state before event delivery on both clients.

## Capabilities

### Modified Capabilities

- `offline-entry-runner` simulates session time and world membership at level 9.

## Impact

Level 9 character providers and runner event handling. No new scenario inputs.
