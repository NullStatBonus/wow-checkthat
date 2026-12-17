## Why
Era reported the macro editor loaded without creating it. Generic trait snapshots lacked lifecycle callbacks.

## What Changes
Load the pinned Classic editor through its own TOC and XML. Exercise explicit generic trait changes and active spec selection.

## Capabilities
### Modified Capabilities
- `offline-entry-runner` loads the stock editor and publishes trait changes.
- `scenario-coverage` observes Era trait and specialization events.

## Impact
Level 9 runner, source loader, fixtures, coverage observer, documentation and tests.
