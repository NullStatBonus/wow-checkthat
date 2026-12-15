## ADDED Requirements

### Requirement: Multicast choice updates and detached notification records
Level 9 SHALL publish changed multicast choices before notifying listeners and return independent level toast records.

#### Scenario: Replace multiple slots
- **WHEN** a single character snapshot changes several multicast slots
- **THEN** the listener sees all new choices in one callback

#### Scenario: Edit a level toast
- **WHEN** an addon modifies a returned toast
- **THEN** subsequent queries and the pending notification queue remain unchanged
