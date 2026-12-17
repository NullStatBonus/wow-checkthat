## Why
The cycle cache can hide differing fields in required assertions (#534).

## What Changes
Compare each pair of tables once by identity in deep assertions.

## Capabilities
### Modified Capabilities
- `offline-entry-runner` specifies how cycles affect deep comparisons.

## Impact
Shared hook and addon test assertions. No format, player API or simulator level changes.
