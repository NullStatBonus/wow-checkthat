## Why
Era catalog events depended on unrelated UI features. The observer missed queue removal and pet tree changes.

## What Changes
Share catalog transitions and observe explicit pet and queue changes.

## Capabilities
### Modified Capabilities
- `offline-entry-runner` handles catalog and pet transitions.
- `scenario-coverage` observes queue removal and shared callbacks.

## Impact
Level 9 fixtures, observation recipes, documentation and tests.
