## Why

The stricter confidence report exposed two empty initializers in the packaged RowCheck control (#531). One masked a working panel button implementation.

## What Changes

- Restore the modeled button loader.
- Initialize scroll frame offsets, slider bounds, arrows and thumb visibility from the client source.

## Capabilities

### Modified Capabilities

- `offline-entry-runner` models initial state for both panel controls at level 9.

## Impact

Fake UI helpers, tests and measured contract documentation. No in-game files change.
