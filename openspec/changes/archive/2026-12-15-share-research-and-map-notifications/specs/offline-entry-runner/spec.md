## ADDED Requirements

### Requirement: Era research and map notifications
Level 9 SHALL accept explicit Era survey outcomes and map open notifications independently of panel functions.

#### Scenario: Survey and map inputs
- **WHEN** an Era test supplies a valid survey outcome and a map follower type
- **THEN** the corresponding callbacks carry four numbers and one follower type respectively without adding service APIs

#### Scenario: Era closes research
- **WHEN** archaeologyOpen changes from true to false
- **THEN** the runner emits ARCHAEOLOGY_CLOSED once without arguments
