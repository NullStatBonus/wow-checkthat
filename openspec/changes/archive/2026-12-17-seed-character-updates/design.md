## Decisions

Exercise actual addon event handlers with character state changes. Require the rendered label and event source, and verify each mutation against its own diagnostic. Use the existing worker pool and candidate gates (#495). Simulate a deterministic order for the two unit updates.

## Non-Goals

No live event ordering, rendering or complete addon compatibility claim.
