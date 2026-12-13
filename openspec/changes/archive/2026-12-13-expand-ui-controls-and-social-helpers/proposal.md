## Why

Shared UI helpers can return nothing, leave stale state or lose delayed callbacks. The coverage probe also credited empty hooks from providers omitted from a second list of source files.

## What Changes

- Connect level 9 controls, dropdowns, timers, settings, sound messages and frame locks to fixture state.
- Exercise shared item scans, delayed loads, flags, layouts, quest buttons, alerts, social queues and report data.
- Check every modeled provider for empty hook bodies before counting method coverage.

## Capabilities

### Modified Capabilities

- `offline-entry-runner` models additional shared client behavior and classifies empty callbacks consistently.

## Impact

Changes affect the offline harness, coverage probe, tests and contracts. No addon API, plan revision or release changes.
