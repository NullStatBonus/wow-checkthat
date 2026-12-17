## Context

CTProbe reports dungeon and raid finder enabled on Forever and disabled on Era. Stock GroupFinder maintains selections independently from live queues.

## Goals / Non-Goals

Simulate deterministic local transitions. Exclude live matchmaking, undocumented role member results and exact server timing (#770).

## Decisions

Keep the original queue as the primary row. Track additional slots separately. Refill caller-owned tables. Use the existing dungeon catalog, feature gates and lock data. Separate selected roles from premade role availability.

## Risks / Trade-offs

Queue changes are synchronous. Tests cover blocked joins, duplicate requests, independent categories, malformed references and prior fixture shapes. Live server rejection rules need further evidence.
