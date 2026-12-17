## Decisions

Keep the vararg count across nil results. Copy table keys and values with a single identity map. Reuse the stack path mapper and per-client exclusions. Use existing unit selection and expansion state.

## Non-Goals

Native execution taint (#635), ICU transforms and OS keyboard behavior (#640), client scan timing (#598), and trial commerce (#626).
