## Context

The shared Blizzard indicator uses virtual seat indices independently of display order. Forever loads this UI. Era excludes it from the TOC.

## Goals / Non-Goals

Simulate explicit seating scenarios. Do not activate excluded frames or generate player input. Default action bar initialization remains separate (#808).

## Decisions

Reuse player.seats for occupants and flags. Resolve the player by character and realm. Require explicit permissions, preserve each seat’s properties and notify after mutation. An optional vehicleIndicator provides the texture and ordered coordinates.

## Risks / Trade-offs

Root seat control, switch permissions and synchronous event timing are simulated. Live transitions and server authorization are unmeasured. The stock layout test supplies action bar anchors.
