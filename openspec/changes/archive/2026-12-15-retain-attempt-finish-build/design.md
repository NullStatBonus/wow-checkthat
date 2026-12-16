## Decisions
Record the changed build when committing a verdict. Ending a run preserves all completed attempts. An older attempt without a build uses the run build. Treat an attempt spanning builds as stale for single-build drift and exclude it from numeric fixtures.

## Non-Goals
No attempt to infer transitions in historical records. The plan revision, addon integration rules and release policy remain unchanged. See #493 and #496.
