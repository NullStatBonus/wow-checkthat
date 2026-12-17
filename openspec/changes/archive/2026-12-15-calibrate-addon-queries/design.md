## Context
Both pinned AddOnsDocumentation files and both H9 captures agree on six results. The probes also record an error for a nil addon name.

## Goals
Catch incompatible addon queries before live testing under #494.

## Decisions
Use the existing provider and substitute the local fixture name, title, notes and installed count. Compare result counts, sparse returns, error messages and case behavior.

## Risks
The test fixture has no required dependencies and cannot establish stock addon security or installation state.

## Non-Goals
No stock UI duplication or changes to earlier levels.
