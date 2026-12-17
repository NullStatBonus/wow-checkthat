## Decisions
Reuse the existing weak registry of client-owned tables. Register metatables and their method tables at setup and when a type first initializes. Preserve the distinction between a shared table and an addon copy.

## Non-Goals
No change to ownership across addons, native error wording or the defaulted classification of table.freeze (#869).
