## Context
Four Forever parent relationships varied between scans.

## Goals
Preserve measured roots and resolve parent conflicts consistently.

## Decisions
Use a single complete capture per build. Keep agreeing partial readings for holes. Reject mixed builds before writing.

## Risks
Frames can change parents after login. Calibration compares snapshots and representative runtime lookups.

## Non-Goals
Live layout changes and unrelated security behavior (#864) stay outside this calibration (#494).
