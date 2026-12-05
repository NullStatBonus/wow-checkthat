## Why

A survey of 46 installed addons in the fake client (2026-12-05) found two gaps that need no new offline level:

- Two addons failed to load offline although the game loads them: an unknown string escape such as `"Interface\Minimap"` (LuaJIT rejects it, Lua 5.1 reads the letter) and a `\x` escape the scan fails (#375). AGENTS.md lets a check fail only code the game rejects.
- 93% of the game functions those addons reference answer nothing offline, and nothing tells the developer which ones their addon called (#372).

## What Changes

- The Lua 5.1 scan reports an unknown escape (`\M`) as well as `\x`, `\z` and `\u{`, as warnings. The runner loads such a file with the string Lua 5.1 makes (the backslash dropped) instead of failing the load. Other findings still fail the load.
- The runner result gains `warnings` (scan warnings) and `emptyCalls` (`{name, count, args?}` for each client stub the addon or its libraries called that answered nothing; test and hook code left out). Mocked functions are not listed.
- `ct test` and `ct offline` print the warnings and an advisory "answered nothing" list. Exit codes do not change.
- `ct recordings --suggest FOLDER` runs the addon's ct tests and prints the `/ctp record` lines for the calls CTProbe can record.

## Capabilities

### Modified Capabilities

- `offline-entry-runner`: the Lua 5.1 scan requirement (escapes are warnings), a new requirement for the "answered nothing" report and `--suggest`.

## Impact

`tools/lua51_check.lua`, `tools/entry_runner.lua`, `tools/addon_test.lua`, `tests/harness.lua` (`generic`, `H.recordEmptyCalls`), `tools/ct.py`, docs. Additive: new result keys and a new flag; `--src` stays required in practice for a conversion. No CheckThat/ change, no version bump.
