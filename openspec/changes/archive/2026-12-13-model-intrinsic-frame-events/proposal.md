## Why

Packaged event controls lost callbacks when an addon installed its own script. The world map also lacked scroll controller behavior.

## What Changes

- Initialize four event control types with their native base widgets at level 9.
- Retain callback order across XML templates and script replacement.
- Model map bounds, movement and zoom from supplied state.

## Capabilities

### Modified Capabilities

- `offline-entry-runner` supports intrinsic frame callbacks and map scrolling.

## Impact

Offline harness, source XML import, inventory and test bundle. No changes to the shipped addon.
