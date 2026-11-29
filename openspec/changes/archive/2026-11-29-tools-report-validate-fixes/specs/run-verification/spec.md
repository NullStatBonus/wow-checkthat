## ADDED Requirements

### Requirement: Tools say where a check looked
`ct.py report` and `ct.py browse` SHALL label a check's source "whole log" for `scope: session` and "since the run started" for `since: run`, and SHALL mark excerpt lines only for checks whose positions count from the attempt's first new line. They SHALL show an outcome's `unchecked` count, and `ct.py report --format json` and `--format junit` SHALL keep it. Reading a run SHALL refuse an `unchecked` that is not a whole number of at least 1.

#### Scenario: Run-scoped check in the viewer
- **WHEN** `ct.py browse` shows a failed `scope: run` check whose hit is at position 1
- **THEN** its source reads "since the run started" and line 1 of the excerpt carries no marker

#### Scenario: Unchecked lines
- **WHEN** an unverified outcome has `unchecked: 2`
- **THEN** the report says "2 not checked (they took too long)" and the JSON report has `"unchecked": 2`
