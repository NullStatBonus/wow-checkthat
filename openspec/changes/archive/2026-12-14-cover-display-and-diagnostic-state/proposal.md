## Why
Tests cannot observe the cinematic mouse override or frame text accumulation. Some display and queue queries lack explicit fixture inputs.

## What Changes
Expose local display state, a bounded diagnostic buffer, resistance pairs and rated queue requests. Separate the disabled vendor signal from shared events.

## Capabilities
### Modified Capabilities
- offline-entry-runner
- scenario-coverage

## Impact
Level 9 fixture providers, event inventory reporting, tests and guides.
