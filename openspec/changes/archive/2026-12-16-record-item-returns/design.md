## Decisions

Compare the merged result with the recorded arity and nil positions. Lua cannot identify which positions the caller reads. Apply the limit to the call and exclude test setup. Preserve zero, false and empty text.

Extend the pending revision 2 item file with optional fields from the same ID lookup. Keep item links and owner information out of the harvest. Use existing export validation for game text and reject invalid numeric fields.

## Non-Goals

No new client calls, refresh of bundled data or inference of absent descriptions. This check cannot verify the values of present fields.
