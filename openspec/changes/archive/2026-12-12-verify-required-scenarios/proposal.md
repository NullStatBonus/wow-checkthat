# Proposal
## Why
#492 reproduced HIGH on both clients for an empty test. JUnit also ignores a failing confidence threshold.
## What Changes
Add an opt-in scenario manifest and require observed, named assertions. Apply requested gates in all reporters.
## Capabilities
### New Capabilities
- `scenario-coverage` tracks declared outcomes on each client.
### Modified Capabilities
None.
## Impact
Tools, tests and author docs only.
