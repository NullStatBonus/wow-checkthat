## Context
All defect workers start in fresh processes. A per-process cache cannot amortize startup across faults.

## Goals
Avoid repeated parsing while preserving evidence and client isolation.

## Decisions
Read the bundle once in Python. Write only the matching build and groups consumed by recordedGaps to the existing temporary directory. Pass the path in the private worker job. Keep local addon tests and controls on the original source.

## Risks
New static providers must keep the selected groups in sync. Tests compare both files with their source and reject missing or wrong-client files.

## Non-Goals
No persistent cache, shared Lua state or changes to fault detection (#495).
