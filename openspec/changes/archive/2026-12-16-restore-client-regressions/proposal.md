## Why

Full verification exposed stale calibration inputs, level 8 drift and stock UI setup failures after client refresh (#930).

## What Changes

Update the hook manifest from both pins, isolate level 9 helpers, and replay older profiles with their original input conditions. Restore missing stock fixture setup.

## Impact

Offline harness and tests for Era and Forever. No live commands or format changes.
