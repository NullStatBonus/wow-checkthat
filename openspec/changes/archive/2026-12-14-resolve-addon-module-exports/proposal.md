## Why
Forever stock files use relative imports. Addon TOC loads discard returned values. Debug map, kiosk and legacy talent calls lack fixture coverage.

## What Changes
Reuse the local module resolver during Forever loads. Capture supported request arguments and expose explicit talent values.

## Capabilities
### Modified Capabilities
- offline-entry-runner

## Impact
Level 9 TOC execution, fixture providers, agent guidance and targeted tests.
