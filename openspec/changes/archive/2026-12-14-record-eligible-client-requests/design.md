## Context
The two client censuses expose different queue and item APIs. A client query can be present when the panel is unavailable.

## Goals
Preserve client boundaries and let tests inspect arguments independently of downstream results.

## Decisions
Use existing queue snapshots and interactions. Share the queue membership provider. Keep playlist fields on Forever. Restrict experience selection to explicit BlizzCon fixtures. Require a selected item or an active legendary crafting interaction before recording an item request.

## Risks
Some signatures come from historical panels. No trace provides proof of server acceptance.

## Non-Goals
Protected player actions, activating unavailable panels, executing transactions and live matchmaking remain outside this work (#547).
