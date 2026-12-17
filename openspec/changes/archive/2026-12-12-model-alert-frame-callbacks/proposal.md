## Why

The packaged runner can queue an alert without filling its frame. Source callbacks can also stop after a partial update when a client dependency is unavailable.

## What Changes

- Bind built-in queues to setup, coalescing and release behavior for both clients.
- Model shared proxy references and preserve the distinction between queued and displayed rewards.
- Check all census queue callbacks and exercise representative state changes with and without local UI trees.

## Capabilities

### Modified Capabilities

- `offline-entry-runner` models alert setup and pooled frame reuse.

## Impact

Level 9 fixtures, tests, installation bundle and contracts. No shipped addon or format changes.
