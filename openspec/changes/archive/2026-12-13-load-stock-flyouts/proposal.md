## Why

Forever radial flyouts copy an incomplete popup parent when the loader omits Blizzard_Flyout (#800).

## What Changes

Load the stock popup definitions before the gamepad addons.

## Capabilities

### Modified Capabilities

- `offline-entry-runner` supplies inherited popup operations in source mode.

## Impact

Level 9 UI source loading and regression tests.
