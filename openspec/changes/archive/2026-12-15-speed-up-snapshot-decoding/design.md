## Decisions
Allocate a fragment list at the first escape. Keep the same delimiter search, surrogate validation and error offsets. Compare decoded client tables with the previous reader and count joins in a deterministic regression test.

## Non-Goals
No shared mutable snapshot cache, new file format or change to accepted input.
