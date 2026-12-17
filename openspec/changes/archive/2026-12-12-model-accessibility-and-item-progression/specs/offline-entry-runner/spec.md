## ADDED Requirements

### Requirement: Progression items, service requests and speech settings

Level 9 SHALL isolate progression and character service changes from live accounts and use client-specific combat audio categories.

#### Scenario: Selected item
- **WHEN** a fixture selects an eligible power
- **THEN** its progression state belongs to the selected item

#### Scenario: Local service
- **WHEN** a simulated transfer request succeeds
- **THEN** only fixture stock changes

#### Scenario: Unsupported category
- **WHEN** a combat audio setting targets a category beyond the recorded range
- **THEN** the setter rejects the change
