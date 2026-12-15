## Decisions

Reuse checkout verification for the selected TOCs and pass the absolute source directory to each Lua job. Count a selected legacy test as zero providers in this mode. Keep the minimum over reloads and jobs. Reuse existing source error reporting. Add the pin in JSON format 8, text and JUnit.

## Non-Goals

Ordinary tests retain their existing behavior. Individual helper checks still require an assertion of the installed provider and its effect. See #848.
