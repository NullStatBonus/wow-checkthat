## ADDED Requirements

### Requirement: Observe catalog and direction changes
Event coverage SHALL exercise fixture changes through the character runner.

#### Scenario: Era listener delivery
- **WHEN** the probe changes Eclipse direction and supplies then removes a random dungeon pool
- **THEN** the listener observes one direction argument and zero catalog arguments on each respective callback
