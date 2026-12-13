## Why

Level 9 still uses fixed answers for addon-used runtime, localization, display and UI calls.

## What Changes

Connect supported runtime calls to the simulator, keep dynamic script execution disabled and surface missing display records.

## Capabilities

### Modified Capabilities

- offline-entry-runner: Resolve client-specific runtime, display, locale and UI state.

## Impact

Offline client and focused checks for #639 through #642.
