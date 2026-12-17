## Decisions
Share diagnostics with ctx.assertClean. Audit each load before restoring globals. Report a failed test without inventing an error-handler callback or exposing table values.

## Non-Goals
Immediate interception of direct Lua assignments and restored changes remains open under #869.
