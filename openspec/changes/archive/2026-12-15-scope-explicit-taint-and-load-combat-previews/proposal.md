## Why
Explicit taint had no effect in stock handlers. Forever chat settings could not format combat previews.

## What Changes
Scope explicit execution taint to the current path. Load the pinned Forever preview formatter with private dependencies.

## Capabilities
### Modified Capabilities
- `offline-entry-runner` handles explicit execution taint and stock combat previews.

## Impact
Level 9 simulator, runner callback dispatch, UI source loader, tests and documentation.
