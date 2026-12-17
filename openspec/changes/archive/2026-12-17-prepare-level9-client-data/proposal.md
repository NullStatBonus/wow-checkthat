## Why
Each isolated level 9 worker repeats the same JSON parsing and indexing for both clients (#499).

## What Changes
Prepare verified client data once per large batch. Preserve isolated processes, direct runs and alternate roots.

## Impact
Lua test runner only. No shipped addon or integration changes.
