## Context

Era and Forever share popup mixins but differ in difficulty IDs, audience, loot choices and click dispatch. The existing shared fallback used ID 8 for both third dungeon entries. The Forever override uses 23.

## Goals / Non-Goals

Model active callbacks (#547). Native rendering, server permissions, account changes and protected input remain outside this work (#644, #701, #747).

## Decisions

Use the existing party resolver for both assignment reads and writes. Keep the opt-out choice local to each client and unknown until set. Share the journal base difficulty mapping with global difficulty comparisons. Replace the duplicate difficulty fallback and regenerate inherited callbacks after binding the overrides. Drive social and widget tests with explicit records.

## Risks / Trade-offs

The default UI dispatch does not establish live feature availability. Raid tests observe the requested difficulty change at the dispatch boundary. Vanilla lacks the expansion level table entry used by the downstream handler. The journal mapping falls back to the input ID and cannot establish unrecorded relationships.
