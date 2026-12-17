## Why

The inventory counted alert queues and tracker methods whose runtime state was missing. Addon tests could miss incorrect queue order or fail before a countdown began.

## What Changes

- Model alert queues and delayed countdowns on both clients.
- Bind selected UI source callbacks to chat, audio, tracker and game state.
- Keep unavailable alert setup visible in confidence reports.

## Capabilities

### Modified Capabilities

- `offline-entry-runner` supports stateful alerts and selected source callbacks.

## Impact

Level 9 test harness, coverage reporting, fixtures and integration documentation. No shipped addon or plan format changes.
