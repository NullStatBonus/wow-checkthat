## Why
Confirmed empty extension points should stay empty. Treating them as implementation work encourages duplicate behavior. Source regressions can hide behind unrelated gains (#783).

## What Changes
Add work counts to inventory reports and compare each source-enabled entry with the trusted baseline.

## Capabilities
### Modified Capabilities
- `offline-entry-runner` reports unresolved work and checks source coverage.

## Impact
Maintainer commands only. Existing totals and CSV classes stay unchanged.
