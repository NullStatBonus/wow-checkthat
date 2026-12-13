## Why

Widely used panel toggles accepted calls without changing panel state. Initially visible windows also blocked actions on idle clients.

## What Changes

- Initialize hidden panels from client XML and connect panel controls to active frames.
- Resolve visible gossip rows and selected quest objectives from character data.
- Check behavior with and without matching UI source and preserve unresolved callback classifications.

## Capabilities

### Modified Capabilities

- `offline-entry-runner` models additional level 9 client panel transitions.

## Impact

Harness, offline UI helpers, character state, inventory checks and documentation. No shipped addon, schema or plan changes.
