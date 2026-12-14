## Why

Forever tutorial callers receive empty pointer, glow and drag methods despite local source availability (#801). The virtual translation also loses the drag offset.

## What Changes

Load the stock tutorial pointer and effects scripts. Restore missing drag animation wiring and retain translation coordinates.

## Capabilities

### Modified Capabilities

- `offline-entry-runner` tracks tutorial cue and translation state.

## Impact

Forever source loading and level 9 translation objects on both clients.
