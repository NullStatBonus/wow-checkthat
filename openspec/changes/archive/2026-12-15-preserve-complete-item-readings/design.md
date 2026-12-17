## Decisions

Use the existing I6 completion flag and require at least one row. Leave work in progress in SavedVariables. Advance the source bundle build even when I6 is unfinished so earlier data cannot certify that build. Validate numeric item columns and repack them before writing. Preserve zero prices and false reagent flags.

## Non-Goals

Collection pacing and requests remain unchanged. The expanded inventory remains quarantined under #844.
