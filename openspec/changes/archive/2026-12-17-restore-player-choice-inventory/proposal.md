## Why

The Forever login census on build 71427 omitted 262 method names from Blizzard_PlayerChoice. The standalone comparison against main reports each omission as a regression.

## What Changes

Restore the earlier method declarations after a successful load. Verify each method against the baseline. Keep the login census intact.

## Capabilities

### Modified Capabilities

- `offline-entry-runner` reports optional method coverage in the loaded state.

## Impact

Level 9 harness, packaged client metadata and the standalone API comparison. No addon update.
