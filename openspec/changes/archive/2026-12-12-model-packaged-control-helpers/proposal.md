## Why

High-use settings, menu, layout, slider, input and list helpers still accepted calls without the state changes addon code expects. A released row could remain in a source-backed list.

## What Changes

- Share callback and owner state across control operations.
- Model layout and input callbacks and remove stale rows after a provider flush.
- Check behavior and inventory classifications for both clients.

## Capabilities

### Modified Capabilities

- `offline-entry-runner` gains level 9 control state checks.

## Impact

Offline harness, focused tests and integration documentation. No addon or plan format changes.
