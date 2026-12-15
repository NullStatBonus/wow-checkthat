## Why
Both clients expose GetBattlegroundPoints. Its empty stub breaks callers expecting two numbers.

## What Changes
Reuse the existing typed return provider with the historical team argument and two numeric results.

## Impact
Level 9 defaults on both clients. No active scoring simulation.
