## MODIFIED Requirements

### Requirement: Complete CI evidence

The required test status SHALL depend on complete Lua and Python suites and required checks. Independent Python jobs SHALL build plans and fresh export, hit and probe fixtures.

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
