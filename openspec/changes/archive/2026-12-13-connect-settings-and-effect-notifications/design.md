## Decisions

Share the synchronous event helper used by adventure maps and combat logs. Preserve two nullable panel arguments. Copy effect records on read because stock Lua replaces trajectory and behavior IDs in place. Only Forever declares the update event.

## Non-Goals

Effect playback and animation timing remain open under #644. No stock script copies or client scans.
