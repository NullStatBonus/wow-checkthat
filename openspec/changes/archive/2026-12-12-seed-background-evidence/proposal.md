## Why
The existing defects cover event handling and delayed purchases but leave addon reports across hidden views, replacement and reload untested (#495).

## What Changes
Add three paired scenarios that exercise the public CheckThat API from real addon callbacks. Require the expected event source and successful control assertions for each client.

## Capabilities
### Modified Capabilities
- `seeded-regressions` checks delayed and restored addon evidence on both clients.

## Impact
Trusted test fixtures, corpus checks, release verification and documentation. No shipped addon changes.
