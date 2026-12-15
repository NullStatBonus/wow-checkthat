## Context
Both clients supply combat and bag event payloads. Forever supplies the scene manager and challenge tracker.

## Goals
Exercise real UI listeners through explicit offline actions and keep live player actions manual.

## Decisions
Use the existing combat provider for attributed hits. Send deletion requests through simulated world clicks. Preserve the original stack by omitting its GUID on a split. Connect the achievement listener to the active registry. Use stock dropdown and checkout queries.

## Risks
Bag event order and the split cursor payload have no live capture. Simulated checkout covers visibility only.

## Non-Goals
No live input automation or transactions. Other inventory and event gaps stay in #547 and #545.
