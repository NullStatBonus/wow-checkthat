# Proposal

## Why

The pinned Blizzard UI job took 7m29s of the 8m01s CI run on #1012. Both source preparation and offline verification queue independent client work sequentially. Additional clients would extend the wait.

## What Changes

- Schedule independent work from the configured client list, including source checkout, verification, inventory, baseline comparison, source scans and offline plan blocks.
- Give clients a turn before scheduling more files from the first client.
- Run packaged verification alongside the inventory in CI and release checks after source validation.
- Keep single-client requests, explicit worker limits, fail-fast semantics, report order and cross-client validation intact.

## Capabilities

### Modified Capabilities

- `test-execution` covers concurrent client scheduling and result checks.

## Impact

Developer tools and CI for #499 and #1003. No new client data, addon release or plan format.
