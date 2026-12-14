## Why

The stock color loader has no palette during startup. Event buttons, loot actions and item overlays lack native state.

## What Changes

Rebuild color exports from paired census records. Connect minimap event requests, item conditions and loot interactions to existing fixtures.

## Capabilities

### Modified Capabilities

- `offline-entry-runner` supplies palette data and additional interaction state.

## Impact

Offline level 9. Refs #547, #719, #701, #595, #591 and #628.
