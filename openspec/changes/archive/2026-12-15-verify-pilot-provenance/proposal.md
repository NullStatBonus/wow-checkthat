## Why

Worker validation reproduced false passes for reordered steps and conflicting source reports. Reloading could also replace the first Macros load observation.

## What Changes

Check saved plan order, source mode and writer versions. Keep accepted CTProbe observations across a reload.

## Impact

Evidence extraction, release checks and focused Forever listener (#493, #494, #496, #567).
