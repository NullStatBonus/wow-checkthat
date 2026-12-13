## Why

An addon that depends on an assumed channel count could earn HIGH confidence on both clients. The coverage inventory recognized the default but runtime verification did not (#530).

## What Changes

- Track uses of fixed answers and no-ops in the level 9 default provider.
- Report chosen default names separately from typed defaults for addon tests and verified offline blocks.
- Preserve successful test outcomes and apply the existing confidence thresholds.

## Capabilities

### Modified Capabilities

- `scenario-coverage` includes observed uses of chosen defaults in simulation confidence.

## Impact

Fake client, runners, report formats, integration guidance and tests. No player addon changes.
