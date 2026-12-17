## ADDED Requirements

### Requirement: Incoming item event attribution
Event reporting SHALL keep explicit incoming item notices separate from simulated state transitions.

#### Scenario: Injected enchant completion
- **WHEN** an addon receives enchant completion only from an incoming item fixture
- **THEN** coverage counts the event as inbound only
