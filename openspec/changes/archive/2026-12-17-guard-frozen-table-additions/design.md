## Decisions

Install a private write guard only when the table has no metatable. Keep raw reads, length and iteration on the original object. Hide the guard from addon getmetatable and use a weak registry scoped to harness snapshots. Retain shallow audits for overwrites and deletions.

## Non-Goals

Existing keys, preexisting metatables and ownership restrictions remain open in #869. The Era observation informs the Forever model by analogy.
