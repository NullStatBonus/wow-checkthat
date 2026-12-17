# Proposal

## Why

Addon callers imply different score paths. An offline fixture cannot establish what a client returned during play. Repeated collections for rare events are costly.

## What Changes

- Opt in once with CTProbe to collect a bounded set of gameplay observations alongside the existing passive event window.
- Compare direct team results with independent widget totals from the same sample. Keep unrelated signals, quiet sessions and partial evidence distinct.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `client-probe` adds build-specific workflow observations for #989.

## Impact

Both development probe TOCs, saved observations, offline checks and operator instructions change. No packaged addon or integration contract changes.
