## Why
A selection conflict on the probe build could trigger a repeat run or disappear behind an earlier pass when the simulator was on another build.

## What Changes
Show the probe build's conflicts separately and withhold player instructions when the export needs repair.

## Impact
Add optional probeConflicts to verification report format 15. Older reports stay readable.
