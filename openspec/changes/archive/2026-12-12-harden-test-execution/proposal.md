# Proposal
## Why
#499 found one Python class taking most of the parallel stage. #500 concerns malformed versions bypassing release rules. #501 found an opt-in source test losing both paths.
## What Changes
Schedule independent tests separately, preserve opt-in source paths and verify claimed version increases.
## Capabilities
### New Capabilities
- `test-execution` describes test scheduling, source isolation and release checks.
### Modified Capabilities
None.
## Impact
Development runners, policy, tests and maintenance instructions.
