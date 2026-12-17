## Why

Frame auto-hide calls are inert despite a stock driver on both tracks. Missing argument scrubbing prevents the driver from reading geometry.

## What Changes

Load only the stock hover script from the restricted addon. Connect frame handles to the driver and supply the documented scalar filter.

## Capabilities

### Modified Capabilities

- `offline-entry-runner` supports source-backed hover expiry.

## Impact

Offline level 9. Refs #547, #753, #846.
