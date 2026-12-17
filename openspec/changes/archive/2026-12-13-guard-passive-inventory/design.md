## Decisions

Check dispatch with inert functions and both saved fixture catalogs. Check argument counts, maximum calls per update and the caller's live diagnostic locals. Keep the player out of crash reproduction.

## Non-Goals

The exact native fault remains unresolved (#844). No reproduction, expanded scan or new live evidence is required. No offline test can prove that a native implementation is safe.
