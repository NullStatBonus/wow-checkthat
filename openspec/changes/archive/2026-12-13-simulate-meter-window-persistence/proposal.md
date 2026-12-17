## Why

Offline windows could miss events, lose saved state or use an unclickable frame for a button template.

## What Changes

Connect Forever meter windows and menus, restore runtime registration and model keybinding, spell, transform and roster controls.

## Capabilities

### Modified Capabilities

- `offline-entry-runner` preserves window state and callback lifetimes across template creation, visibility changes and reuse.

## Impact

Harness, UI source loader, portable fixtures, coverage tools and tests. No shipped addon changes.
