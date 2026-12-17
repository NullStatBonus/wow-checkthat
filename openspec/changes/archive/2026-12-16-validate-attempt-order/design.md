## Decisions

Run.lua assigns each new attempt its one-based position. Use this invariant in both strict consumers. Accept absent numbers for compatibility. Treat an unfinished predecessor as inconsistent evidence.

## Non-Goals

Do not rewrite saved runs, reorder attempts by clock time or require additional in-game observations for valid retries.
