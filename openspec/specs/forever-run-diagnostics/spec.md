# forever-run-diagnostics Specification

## Purpose
Use measured Forever behavior to improve the pilot and error capture.

## Requirements

### Requirement: Limit handler work
CheckThat SHALL leave the handler alone at idle startup, preserve the previous handler and prevent recursion through its own wrapper.
#### Scenario: Re-entry
- **WHEN** the previous handler calls the current one again
- **THEN** the previous handler runs once and the original error is recorded once
#### Scenario: Warning
- **WHEN** the game sends repeated CheckThat execution-limit warnings
- **THEN** a bounded diagnostic identifies the warning without causing another handler cycle

### Requirement: Check observed scroll and click behavior
The pilot SHALL accept either 191 or 192 for a saved row of 12 and still require a player verdict. The level 9 Forever probe SHALL reproduce the measured programmatic click sequence.
#### Scenario: Rounded scroll
- **WHEN** the row is 12, the offset is 191 and the player passes
- **THEN** the final result passes
#### Scenario: Incorrect position
- **WHEN** the offset is 190
- **THEN** a player pass cannot override the discrepancy
