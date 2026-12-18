# Spec Delta

## ADDED Requirements

### Requirement: Deterministic test partitions

CI SHALL run each discovered Lua file and Python scheduling unit in one partition of its suite independently of machine-local timings. Each partition SHALL fail for invalid selection, an empty selection, a missing result or a test failure.

#### Scenario: Different execution environments

- **WHEN** independent jobs select all partitions of the same revision with different worker counts
- **THEN** their combined test IDs equal the serial set with no duplicates

#### Scenario: Missing worker output

- **WHEN** a worker exits successfully but omits a selected result
- **THEN** its partition fails

### Requirement: Complete CI evidence

The required test status SHALL depend on complete Lua and Python suites and required checks. Independent Python jobs SHALL build plans and fresh export, hit and probe fixtures.

#### Scenario: A producer does not write data

- **WHEN** a producer returns success without writing a nonempty fixture
- **THEN** the Python job fails before test discovery

#### Scenario: Failed or skipped dependency

- **WHEN** a required suite or check does not succeed
- **THEN** the aggregate test status cannot succeed

### Requirement: Private preparation for seeded trials

The seeded test runner SHALL reuse verified client surfaces within a batch when supported, preserve a separate process for each fault and client and retain JSON fallback.

#### Scenario: A fault changes a client object

- **WHEN** another fault begins for the same client
- **THEN** the new process receives the original client data
- **AND** data for another root or client remains independent
