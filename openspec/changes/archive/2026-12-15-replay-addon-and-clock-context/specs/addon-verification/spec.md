## ADDED Requirements

### Requirement: Session context in addon and calendar comparisons

Level 9 SHALL distinguish account and character enablement and replay calendar observations without assuming a fixed capture day.

#### Scenario: An addon is disabled for one character

- **WHEN** that character differs from the enabled account default
- **THEN** the aggregate state is Some and the character state is None
- **AND** a saved override survives reset and reload

#### Scenario: A clock tick separates consecutive readings

- **WHEN** the server time was one second below the later local timestamp
- **THEN** the replay advances one second between reads and still checks exact simultaneous time and calendar agreement
