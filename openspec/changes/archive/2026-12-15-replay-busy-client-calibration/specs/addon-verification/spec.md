## ADDED Requirements

### Requirement: Session-specific console and event replay
C3 SHALL compare the completed callback with the saved console metadata. P9 SHALL use the recorded traffic counts as inputs and verify registration, delivery counts and listener cleanup.

#### Scenario: Active session
- **WHEN** a ten-second sample includes aura, health and power events
- **THEN** replay checks each registered delivery without treating the historical idle rate as a client guarantee
