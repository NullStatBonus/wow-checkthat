## ADDED Requirements

### Requirement: Isolated calibration input preparation
The Lua runner SHALL preserve the selected test files, source builds and observation values when sharing preparation across workers. It SHALL discard temporary inputs after the run and honor explicit job counts.

#### Scenario: Multiple waves of calibration files
- **WHEN** the number of calibration files exceeds the worker count
- **THEN** the runner checks each prepared group against the source before isolated workers use it

#### Scenario: Limited CPU discovery
- **WHEN** neither nproc nor sysctl supplies a valid CPU count and getconf reports twelve processors
- **THEN** the default is eight workers and an explicit single worker still runs serially
