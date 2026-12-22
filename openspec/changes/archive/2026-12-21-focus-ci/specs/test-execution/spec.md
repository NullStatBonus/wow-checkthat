## MODIFIED Requirements

### Requirement: Deterministic test partitions

Manual full CI SHALL run each discovered Lua file and Python scheduling unit in one partition of its suite independently of machine-local timings. Each partition SHALL fail for invalid selection, an empty selection, a missing result or a test failure.

#### Scenario: Different execution environments

- **WHEN** independent jobs select all partitions of the same revision with different worker counts
- **THEN** their combined test IDs equal the serial set with no duplicates

#### Scenario: Missing worker output

- **WHEN** a worker exits successfully but omits a selected result
- **THEN** its partition fails

### Requirement: Complete CI evidence

The required test status SHALL require package checks, startup on both clients and applicable PR policy and Windows checks. Finished candidates SHALL pass complete local verification before merge. Manual full CI SHALL require complete Lua and Python suites and integration checks. Independent Python jobs SHALL build plans and fresh export, hit and probe fixtures.

#### Scenario: A producer does not write data

- **WHEN** a producer returns success without writing a nonempty fixture
- **THEN** the Python job fails before test discovery

#### Scenario: Failed or skipped dependency

- **WHEN** a required suite or check does not succeed
- **THEN** the aggregate test status cannot succeed

#### Scenario: Windows changes on the current merge candidate
- **WHEN** the PR changes a Windows input, including removal or rename
- **THEN** the required status SHALL demand the Windows job succeed on that candidate
- **AND** an unknown scope or missing required result SHALL block success
