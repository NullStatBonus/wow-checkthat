## Why

Roster popups need a working autocomplete source. Pending invites and item confirmations must retain their own data. Gamepad editing needs slot boundaries, rollback and override callbacks in the offline client.

## What Changes

Model roster autocomplete, invitation handling and item dialogs on both clients. Add Forever targeting and action editing. Defer only the guild listing callback when the matching client capture disables Club Finder.

## Capabilities

### Modified Capabilities

- `offline-entry-runner` adds explicit action and dialog callbacks and optional gamepad storage offsets.

## Impact

Level 9 models, inventory scope, portable bundle, tests and integration document 26. Existing fixtures remain valid. No shipped addon change.
