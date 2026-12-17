## ADDED Requirements

### Requirement: Isolate a recorded numeric fact
Replay SHALL support an explicit step and fact key on a finished collected run or a one-fact fixture. Extraction SHALL use the matching final attempt and require an independently reproduced assertion failure.

#### Scenario: Failed scroll measurement
- **WHEN** the latest matching finished attempt records an offset below the allowed range
- **THEN** the selected comparison fails with one JUnit case and an optional new fixture contains only the fact and plan digest

#### Scenario: Clipped label at a valid offset
- **WHEN** a player fails the visual card and the position measurement passes
- **THEN** extraction refuses the case and writes no fixture

#### Scenario: Stale or ambiguous source
- **WHEN** client build, version or digest differs or the recorded hit is ambiguous
- **THEN** extraction refuses the case without overwriting evidence
