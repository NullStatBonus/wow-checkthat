## Why
The event list lacked callback flags. Azerite progress had no payload and several client queries returned defaults.

## What Changes
Collect callback metadata, model client-specific fixture reads and observe progress, movement and delve events.

## Capabilities
### Modified Capabilities
- offline-entry-runner
- scenario-coverage

## Impact
Level 9 models and probes, event generator and additive manifest revision. No addon change.
