## Why

Addons can call stock social commands and settings controls that currently return census defaults. This hides incorrect routing and stale UI state in level 9 runs.

## What Changes

- Model direct social command callbacks, panel selection and client guards.
- Preserve accessibility, graphics, language, keybinding, durability and subtitle control state in both inventory profiles.

## Capabilities

### New Capabilities

### Modified Capabilities

- `offline-entry-runner`: Exercise stock callbacks offline.

## Impact

Harness, bundled tests and inventory reporting only. Plan commands and addon formats stay unchanged.
