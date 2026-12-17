## Why

Unit menus, player warnings, attack buttons, channel invitations and scoreboard filters lack native state transitions.

## What Changes

Connect existing player, action, channel and score fixtures to their stock callers on both clients.

## Capabilities

### Modified Capabilities

- `offline-entry-runner` reads player conditions and updates related state.

## Impact

Level 9 only. Refs #547, #583, #612, #632, #838.
