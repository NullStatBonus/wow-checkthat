## Why
Release runs could skip policy holdouts (#537). A packaged verifier could claim offline success without the expected scenarios and faults or leave a stale guide after a failed check (#538).

## What Changes
Share the pinned Linux policy runner installation. Check packaged evidence against the checkout and clear the three generated artifact paths before validation.

## Capabilities
### Modified Capabilities
- `addon-verification` requires policy checks and current two-client pilot evidence.

## Impact
CI, release jobs, toolkit archive checks and documentation. Publication conditions and local optional policy tooling stay unchanged.
