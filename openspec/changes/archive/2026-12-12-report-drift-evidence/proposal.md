# Proposal
## Why
Issue #493 identified stale counts across clients and partial results that can appear fully verified. Test and plan predictions also use different client names.
## What Changes
Match predictions by client and add opt-in evidence verification.
## Capabilities
### New Capabilities
- `drift-evidence` covers comparison against collected runs.
### Modified Capabilities
None.
## Impact
Python CLI, tests and harvesting guide. No addon changes.
