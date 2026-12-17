## Why

Generated community controls accepted calls without changing panel state. A club listing notification arrived before the dialog could use it, and invite times used inconsistent units (#706, #651, #653).

## What Changes

- Connect stock panels, subscriptions, invitations, chat, settings and roster controls to the existing club fixtures.
- Model locale choices and ticket times, keeping the cache immediately available and deferring posting notification.
- Verify both client surfaces with and without local UI source.

## Capabilities

### Modified Capabilities

- `offline-entry-runner` gains level 9 community controls and fixture behavior.

## Impact

Offline harness, bundled files, inventory attribution, tests and documentation. No addon or plan format change.
