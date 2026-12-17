## Why

Loaded panels and bindings depend on missing world controls and vendor, quest and spell state.

## What Changes

Share held inputs, camera views, existing inventory and pending spell state with their callers.

## Capabilities

### Modified Capabilities

- `offline-entry-runner` exposes additional level 9 transitions.

## Impact

Offline fixtures only. Refs #547, #570, #621, #767, #836, #842.
