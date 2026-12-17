## Why

The harness exposes existing vehicle seats but cannot resolve indicator positions, switch virtual occupants or notify listeners of changes (#807).

## What Changes

Connect optional player vehicle layouts and seat permissions to the level 9 simulator. Exercise the stock Forever indicator.

## Capabilities

### Modified Capabilities

- `offline-entry-runner` answers seat queries and updates passenger state.

## Impact

Both simulated clients and agent integration guide revision 34. No in-game code changes.
