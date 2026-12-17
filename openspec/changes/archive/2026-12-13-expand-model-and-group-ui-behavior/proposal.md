## Why

Addons use model controls, container refresh, loot buttons, group confirmations and table helpers that currently return defaults or do nothing. These gaps can hide wrong state during a test.

## What Changes

- Model UI camera inputs, zoom, rotation and Era panning.
- Update bag and group loot controls and handle explicit party confirmations.
- Preserve table helper results and client-specific priority queue behavior.

## Capabilities

### Modified Capabilities

- `offline-entry-runner` supports these interactions at level 9 on the applicable client.

## Impact

The offline harness, tests and fixture documentation change. Existing plans and addon files are unchanged.
