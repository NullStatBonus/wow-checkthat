## Why
The fake client accepted text that failed in both clients when a Lua font string had no font. This could hide addon startup errors.

## What changes
Check font assignment before writing text on Lua-created font strings at level 9. Initialize stock labels and fixtures with fonts. Restore the full historical SetText comparison.
