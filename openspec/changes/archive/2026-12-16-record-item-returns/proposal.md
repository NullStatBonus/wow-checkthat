## Why

An addon received HIGH confidence when a recorded item result omitted values present in the game (#921).

## What Changes

Check replayed return positions against the recorded shape. Keep additional static fields from the existing item call.

## Impact

Both clients read old item files. Incomplete calls can lower confidence. Future harvests retain more values per item.
