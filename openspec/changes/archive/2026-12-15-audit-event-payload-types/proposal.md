## Why
The callback audit accepted a numeric loot confirmation reason and missing recruit attributes because argument counts matched.

## What Changes
Keep field types in both event manifests. Compare primitive Lua types in the event delivery probe, list unchecked events and repair the two fixture inputs.

## Impact
Coverage reports gain additive fields. Earlier event manifests and count-only traces continue to work. Addon test behavior stays unchanged.
