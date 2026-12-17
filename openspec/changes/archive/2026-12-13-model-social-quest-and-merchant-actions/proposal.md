## Why

Vendor purchases ignored token costs. Cursor sales, social actions and quest queries could silently return defaults even when the fixture supplied enough state.

## What Changes

- Settle purchases and cursor sales against current merchant, bag and currency state.
- Connect friend, chat and quest calls to the existing Level 9 fixtures.

## Capabilities

### Modified Capabilities

- `offline-entry-runner` models more shared client APIs.

## Impact

Offline harness, inventory attribution, bundle and focused tests.
