## Why

The high-use inventory exposed default settings controls on both clients, an empty raid notice target and incomplete aura helpers on Forever. The aura formatter also missed exact time boundaries.

## What Changes

- Retain registered layouts, control options, predicates and navigation.
- Simulate fading raid messages, timer maps, tooltip styles and curve-driven durations.
- Check high-use names against each explicitly configured client source.

## Capabilities

### Modified Capabilities

- `offline-entry-runner` provides observable UI state and timer behavior.

## Impact

Offline level 9, focused tests and documentation under #547, #741 and #742. No shipped addon or format change.
