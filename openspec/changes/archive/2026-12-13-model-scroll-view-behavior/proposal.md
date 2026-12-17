## Why

Default scroll methods hide incorrect selection, stale provider callbacks and offscreen rows.

## What Changes

- Simulate scroll controllers, bar interaction, selection and list view state.
- Compute visible indices from element heights and gaps.
- Verify nested method declarations when deriving inherited bindings.

## Capabilities

### Modified Capabilities

- `offline-entry-runner` models scrolling and selection for both supported clients.

## Impact

Changes affect the level 9 simulator, bundle, inventory and focused tests. Earlier levels keep their existing behavior.
