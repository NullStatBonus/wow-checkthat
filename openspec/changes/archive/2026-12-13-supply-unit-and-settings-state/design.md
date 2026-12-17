## Context
Stock frames ask for distinct states that cannot be deduced from health, death or vehicle presence alone.

## Goals / Non-Goals
Use explicit flags and shared driver lists. Physical rendering, physical audio devices and threat calculations are outside #823 and #824.

## Decisions
Use current unit resolution for roster and plate changes. Keep visibility preferences until character reset. Use Classic defaults on both clients and simulate chat enumeration with game driver indexing.

## Risks / Trade-offs
No direct chat index measurement exists. Device names and camera positions are scenario inputs.
