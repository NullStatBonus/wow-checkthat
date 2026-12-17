## Why

Serial edits to one fixture limit verification to two concurrent client checks even with more workers available (#499).

## What Changes

- Prepare an independent copy for each seeded fault after the clean controls.
- Schedule client and fault pairs within the test process limit.
- Use the same automatic worker selection as addon tests.

## Capabilities

### Modified Capabilities

- `seeded-regressions` runs independent faults concurrently and retains deterministic output.

## Impact

Python test tools, archive verification and maintainer documentation. No addon, saved data or report format changes.
