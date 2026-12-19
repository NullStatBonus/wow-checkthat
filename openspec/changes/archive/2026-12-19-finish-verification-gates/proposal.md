# Proposal

## Why

A KeepThat combat card asks the player to move. A diagnostic log about errors currently prevents an honest live verdict (#1024). Separately, contributors wait for a complete local run before repeating the same checks on a PR (#1021). The Windows workflow currently reports outside the required status.

## What changes

- Preserve diagnostics in the exact player import and exclude live judgments from offline credit.
- Require the aggregate PR result to include applicable Windows checks on the merge candidate.
- Let the opt-in Git hook defer full local verification only for a single verified feature push. Retain full verification for releases and ambiguous destinations.
- Record the timing and coverage evidence for the runner layout (#499, #1003).

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `test-plan-authoring` keeps player judgments separate from offline proof.
- `change-gates` defines the protected feature branch exception.
- `test-execution` includes applicable Windows results in the required check.

## Impact

Developer tooling, agent guidance, policy and CI only. No change to the addon, plan format, stored results or package version.
