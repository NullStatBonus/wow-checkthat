## Why

Packaged tests can miss stale button icons, invalid cooldown selections and bar updates because client mixins return empty results.

## What Changes

- Model action button updates, animated status bars and UI widget bars for both clients.
- Model Forever cooldown item selection, invalidation and alert deadlines.
- Verify shared methods against the local client sources and run focused regressions.

## Capabilities

### Modified Capabilities

- `offline-entry-runner` — level 9 display state and transitions.

## Impact

Offline harness, inventory, bundle, tests and contracts. No change to the installed addon or plan format.
