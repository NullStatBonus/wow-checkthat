## Why
Seven callbacks delivered too few arguments on both clients. Counting names alone hid these errors.

## What Changes
Check delivered argument counts against each client catalog and supply missing level 9 arguments.

## Capabilities
### Modified Capabilities
- `scenario-coverage` reports count mismatches and undocumented callbacks separately.
- `offline-entry-runner` supplies the state and action arguments used by the listener.

## Impact
Offline reports, simulator, regression tests and integration guidance. No addon or plan format change.
