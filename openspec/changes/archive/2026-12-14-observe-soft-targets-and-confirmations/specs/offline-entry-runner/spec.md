## ADDED Requirements

### Requirement: Soft targets and interaction state
Level 9 SHALL expose soft unit records and simulate interaction changes using existing character state.

#### Scenario: Soft interaction changes
- **WHEN** the interaction GUID changes
- **THEN** listeners receive previous and current identities subject to Forever identity restrictions

#### Scenario: Pinned Era mastery
- **WHEN** the Era compatibility source is available
- **THEN** its legacy mastery query reads the existing specialization provider

#### Scenario: Forever trade target
- **WHEN** the trade target hover changes
- **THEN** the hover state changes independently of the held cursor
