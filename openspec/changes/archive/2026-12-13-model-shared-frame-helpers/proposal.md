## Why

Shared chat, compact frame and merchant handlers still return placeholders. Untagged empty callbacks incorrectly count as modeled, obscuring gaps and changing results when a source wrapper is installed.

## What Changes

Model shared UI handlers, vector and scroll helpers. Load additional client definitions and classify empty Lua callbacks consistently across providers.

## Capabilities

### Modified Capabilities

- `offline-entry-runner` adds shared UI behavior and corrects callback inventory classification.

## Impact

Offline fixtures, inventory probe, portable bundle and tests for both clients.
