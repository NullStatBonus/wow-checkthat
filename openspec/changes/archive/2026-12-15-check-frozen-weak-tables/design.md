## Context
Weak references can disappear during a collection. A strong snapshot would change the lifetime of entries.

## Goals
Detect mutations to surviving keys and values while allowing normal collection.

## Decisions
Read the original metatable's raw mode and use it on a fresh metatable. Compare raw entries and ignore addon lookup and assignment handlers.

## Risks
Once a weak entry disappears from both tables, a prior deletion can escape detection.

## Non-Goals
Immediate write errors and addon ownership remain unresolved in #869. Keep table.freeze defaulted.
