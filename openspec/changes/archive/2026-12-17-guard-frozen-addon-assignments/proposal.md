## Why
The 71313 and 71427 scratch probes rejected deletion and replacement of existing fields. LuaJIT updated those fields before a later audit could detect the change (#869).

## What Changes
Guard assignment receivers in level 9 addon Lua files belonging to a TOC that mentions freeze. Preserve the original table and mutable write paths. Retain the integrity audit.

## Impact
The two clients can reproduce all six observed operations. Confidence stays limited for unguarded and ownership cases.
