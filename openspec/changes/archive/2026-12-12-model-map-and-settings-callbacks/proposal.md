## Why

Settings writes, map subscriptions and pin placement did not interact in the offline client. Scenario evidence missed events forwarded by Blizzard frames (#560, #561, #562, #564).

## What Changes

Connect level 9 setting writes to change callbacks and map events to provider callbacks. Apply pin scaling and positioning from canvas state.

## Capabilities

### Modified Capabilities

- offline-entry-runner

## Impact

Simulator, scenario observation, documentation and tests. No public format changes.
