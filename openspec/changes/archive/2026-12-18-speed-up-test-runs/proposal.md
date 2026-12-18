# Proposal

## Why

On main at 36e86780, CI waited 14m51s for Lua, then 12m28s for Python. Multiple independent runs build the same fake client. Issues #499 and #1003 track this delay.

## What Changes

- Run independent CI work concurrently, retaining a single required result and all three Lua evidence files Python reads.
- Reduce repeated offline client setup and schedule independent Python methods across workers.
- Compare wall time, work distribution and test results against the existing runners.

## Capabilities

### Modified Capabilities

- `test-execution` gains CI partitioning and isolation checks.

## Impact

Test infrastructure, local verification and CI. No addon, release version or plan format changes.
