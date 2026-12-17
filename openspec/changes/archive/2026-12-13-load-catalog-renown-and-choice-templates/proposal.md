## Why

The matched UI source contains unused catalog, faction and choice callbacks that still appear as stubs (#755).

## What Changes

Load the shared catalog utilities before product cards. Include Forever faction displays and choice variants in the existing late pass.

## Capabilities

### Modified Capabilities

- `offline-entry-runner` resolves additional UI callbacks from local source.

## Impact

Level 9 with matching source configured. Standalone behavior and addon files stay unchanged.
