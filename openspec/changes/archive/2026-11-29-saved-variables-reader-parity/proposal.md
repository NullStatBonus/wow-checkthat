## Why

`tools/sv2json.lua` and the pure-Python reader in `tools/ct.py` are meant to print the same JSON for one SavedVariables file (#352). They differ on four edge cases the game rarely writes: a table whose first child drops out, a `[1]` and `["1"]` key in one table, a backslash before a CR-LF, and bytecode chunks.

## What Changes

- Both readers normalize children first. A table is an array only when the surviving keys are exactly 1..N; otherwise it is an object with string keys. Before, a dropped first child made both tools crash, each with its own error.
- Both readers resolve two keys with one text by one rule (see design.md).
- The Python reader accepts a backslash before CR, LF, CR-LF or LF-CR as one newline, as Lua 5.1 does. It also fails on a raw CR inside a string, as Lua does.
- `tools/sv2json.lua` and `tools/replay_sv.lua` call `loadfile(path, "t")`, so a bytecode chunk does not load.
- Parity tests run both readers on the same inputs.

Output changes only for inputs that crashed or differed. No addon code changes; no version bump.

## Impact

- `tools/sv2json.lua`, `tools/replay_sv.lua`, `tools/ct.py`, `tools/test_ct.py`, `docs/tools-guide.md`.
