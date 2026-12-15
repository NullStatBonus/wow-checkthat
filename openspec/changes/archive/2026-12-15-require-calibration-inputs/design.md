## Context
Build headers alone cannot show whether measurements exist. Single-session calibration tests require a unique reading.

## Goals
Expose missing, mixed and ambiguous evidence per client. Keep offline checks independent.

## Decisions
Use the existing report build fields for unavailable evidence. Check required observation containers and reserve behavior comparisons for the Lua replays. Keep zero-result templates valid. Assign existing build labels before merging new readings.

## Risks
Presence checks cannot certify all field values. Replay tests compare observable behavior. Older format 1 bundles only identify the import build.

## Non-Goals
Physical cursor coordinates, taint attribution and further calibration remain under #494.
