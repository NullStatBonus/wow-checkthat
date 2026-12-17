## Why

The runner missed addon handlers behind EventRegistry and blamed some secure test calls on the addon. Tracing lost mock, timer and frame callback origins. The finder bridge missed role checks for an explicit raid finder ID.

## What Changes

- Attribute client events to the registered addon callback on both clients.
- Separate fixture answers, secure test setup and executed addon handlers when reviewing unresolved calls.
- Preserve role checks with and without the pinned Blizzard UI.

## Capabilities

### Modified Capabilities

- `offline-entry-runner` reports the callers and fixture state used by level 9 tests.

## Impact

Changes affect the offline harness, diagnostic trace, tests and guides. No game addon or saved format changes.
