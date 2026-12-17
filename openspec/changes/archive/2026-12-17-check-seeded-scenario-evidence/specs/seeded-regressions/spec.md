## ADDED Requirements

### Requirement: Check both sides of each seeded comparison
The runner SHALL reject detection credit when the clean scenario or the matching failure depends on unsupported answers or measurements that fail the current measurement gate.

#### Scenario: Clean scenario relies on a nearest measurement
- **WHEN** the working copy passes with HIGH confidence but a scenario uses a nearest answer
- **THEN** the corresponding defect has an invalid control on that client

#### Scenario: Expected failure from a defaulted call
- **WHEN** a faulty copy fails the intended assertion with the expected values but uses a typed default
- **THEN** the runner reports unsupported evidence and counts the defect as missed

#### Scenario: Current measurements only
- **WHEN** the control and faulty copy use only current exact or derived measurements with complete counts and no redactions
- **THEN** those measurements permit credit for the intended failure
