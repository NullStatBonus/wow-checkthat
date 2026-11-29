## Context

Both readers decide "array" before they normalize children. A child that drops (depth over 30, or a function in `sv2json.lua`) can leave a gap, and the encoder then fails with a different error in each tool. Two keys with one `tostring` collide, and the winner depended on table order in Lua and on dict order in Python.

## Decisions

- **Children first.** Normalize every child, then test the survivors. Array when the surviving keys are exactly 1..N (an empty table is an array). Otherwise write an object with `tostring` keys. A gap after a drop therefore gives an object, such as `{"2":2}`.
- **Key collisions.** When two keys have the same text, a string key beats a number key, a number key beats a boolean key, and between two numbers the greater wins. The rule does not depend on table order, so both tools agree. The case `{[1]="a",["1"]="b"}` gives `{"1":"b"}`: the key the file author wrote as text is the deliberate one. Keys that are not a string, number or boolean (Lua only; Python cannot parse them) are left out.
- **Backslash and line breaks.** After a backslash, CR, LF, CR-LF and LF-CR each give one newline (Lua 5.1 `inclinenumber`). A raw CR inside a string is an "unfinished string", as in Lua.
- **Bytecode.** `loadfile(path, "t")` in `sv2json.lua` and `replay_sv.lua`. LuaJIT supports the mode argument. The files come from the player's own WTF folder, so this is hardening, not a trust boundary. The other tools that call `loadfile` read repo files and stay as they are.
- **Compatibility.** Output changes only for inputs that crashed or that the two tools read differently. A table whose children all survive reads as before.

## Non-Goals

- The other `loadfile` calls in `tools/` (they read CheckThat's own files).
- New Lua syntax in the Python reader beyond these four cases.
