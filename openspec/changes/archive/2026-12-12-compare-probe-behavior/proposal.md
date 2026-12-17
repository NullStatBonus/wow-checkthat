# Proposal
## Why
#494 needs reproducible client comparisons. CTProbe replaces its measurement table on login and loses the behavior reading.
## What Changes
Preserve build-bound readings and compare them with the same probe in the offline runner.
## Capabilities
### New Capabilities
- `probe-behavior` checks measured programmatic widget behavior.
### Modified Capabilities
None.
## Impact
Development probe, CLI, tests and measurement guide.
