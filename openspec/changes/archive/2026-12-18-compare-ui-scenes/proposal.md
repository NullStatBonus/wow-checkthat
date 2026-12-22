## Why

Changes in layout can escape Lua assertions. See #1017.

## What Changes

Use optional Playwright for checks, explicit approval and per-client image comparisons.

## Capabilities

### New Capabilities

- `compare-ui-scenes` — Compare captured UI scenes

## Impact

Offline toolkit only. No game files or plan formats change.
