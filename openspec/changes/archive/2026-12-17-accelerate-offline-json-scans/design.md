## Decisions

LuaJIT traces short byte loops. Interpreted Lua was slower with byte loops in a local check, so the game keeps pattern scans. Both paths use one parser for escapes, numbers, depth and duplicate keys. Comparisons cover both return values and error locations.

## Non-Goals

No new persistent caches, dependencies, shared workers or changes to the JSON grammar.
