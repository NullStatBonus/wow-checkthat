## Why

Offline addon checks could miss dialog state changes, dropped startup callbacks, font scale updates and report form errors.

## What Changes

Model supplied dialog, report and console controls and font scaling. Bind event helpers to the active registry.

## Capabilities

### Modified Capabilities

- `offline-entry-runner` supports client-specific UI control behavior and startup callbacks.

## Impact

Test harness, portable bundle, coverage classifications, focused tests and contracts. No shipped addon changes.
