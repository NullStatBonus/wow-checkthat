## Why

Packaged map, gameplay and help functions accepted calls without changing state. Coverage also credited empty functions wrapped by the client UI loader.

## What Changes

- Model map traversal, providers and pins, game rules, player and unit feedback, spell alerts, help tips, tooltips and frame utilities.
- Relay scrollbar changes and remove resize subscriptions on row release.
- Inspect empty client and packaged Lua functions without invoking them.

## Capabilities

### Modified Capabilities

- `offline-entry-runner` models level 9 state changes.
- `scenario-coverage` distinguishes empty bodies from behavior.

## Impact

Offline models, the UI source adapter, coverage probe, focused checks and documentation. No addon or plan format change.
