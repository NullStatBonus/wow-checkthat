## Why
Every fresh offline process decodes large client snapshots. Joining one fragment for each plain key and value adds work.

## What changes
Return plain strings directly. Reuse the escape lookup across strings.

## Impact
Shared JSON reader and focused tests. Existing formats and addon interfaces stay unchanged.
