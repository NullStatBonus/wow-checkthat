## ADDED Requirements
### Requirement: Preserve evidence across isolated defect workers
Seeded defect workers SHALL use the same build and static observations as clean controls. Workers SHALL fail if their assigned snapshot is missing or belongs to another client or build.

#### Scenario: Shared input for independent workers
- **WHEN** multiple defects run for one client
- **THEN** each fresh Lua process reads the same temporary client snapshot
- **AND** a wrong-client snapshot cannot supply a passing result
