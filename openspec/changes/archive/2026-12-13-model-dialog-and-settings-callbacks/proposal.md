## Why

Offline menus can open a dialog without applying its action. Several stock edit controls, settings callbacks and combat log helpers still use placeholder functions.

## What Changes

Connect the shared dialog actions to existing state. Support popup edit scripts, settings registration and combat log controls on both clients.

## Capabilities

### Modified Capabilities

- `offline-entry-runner`

## Impact

Offline level 9 modules, installation checks and inventory attribution. No addon changes.
