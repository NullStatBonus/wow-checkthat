## ADDED Requirements

### Requirement: Camera geometry and client-specific fixtures
Level 9 SHALL read supplied camera poses and transforms, reuse scoped pool and map exports, and honor client availability for frame options, contribution, inventory and talent queries.

#### Scenario: Missing model data
- **WHEN** an addon refreshes a model without a matching camera pose
- **THEN** the harness records a typed default and retains the existing position

#### Scenario: Selected model geometry
- **WHEN** a test supplies a camera-to-model matrix
- **THEN** the transformed point includes translation and supports vector access

#### Scenario: Frame options
- **WHEN** a Forever addon requests a forbidden frame through options
- **THEN** frame creation fails before the name is registered
