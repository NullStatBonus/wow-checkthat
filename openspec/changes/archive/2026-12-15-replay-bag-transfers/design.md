## Context
The I10 captures include partial pickups and default cursor changes. I7 records one bank configuration per client.

## Goals
Compare callback arguments and visible state for #494.

## Decisions
Replay complete moves individually and in a single frame. Use the queued cursor only for GetCursorInfo during bag events. Validate bank access, container sizes and tab field types against the original scene reader.

## Risks
The callbacks establish ordering within a move. The measurement cannot verify frame timing or the Era same-slot cursor state.

## Non-Goals
No swap simulation or account entitlement inference.
