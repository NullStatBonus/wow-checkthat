## Decisions
Load the contiguous menu definitions in the late sandbox. Keep private variables shared within the file and preserve source line numbers. Require both section boundaries. Index the indented menu globals inside the do blocks. Skip startup, frame creation, handler registration and duplicate click handlers. Reuse the existing census replacement checks.

## Non-Goals
No combat log renderer or new filter implementation. Remaining inventory work stays under #547. This change tracks #774.
