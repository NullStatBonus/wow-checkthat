## Decisions
Inspect the caller only for named local or captured calls from test files. Resolve shadowing by selecting the innermost active local. Verify the function source and ignore direct calls to the underlying API. Reuse the current recording logic without collecting local values in reports.

## Non-Goals
Anonymous protected calls such as pcall remain separate (#966). No replacement of game functions or additional execution hooks.
