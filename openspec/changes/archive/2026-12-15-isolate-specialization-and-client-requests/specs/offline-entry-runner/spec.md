## ADDED Requirements

### Requirement: Isolate transient client requests
Level 9 SHALL distinguish configured player and pet specialization requests on Forever, retain the Era index format and clear transient requests on character reset and reload.

#### Scenario: Select a pet index
- **WHEN** the supplied pet specialization exists and the pet flag is true
- **THEN** the trace records that index and flag without altering either specialization

#### Scenario: Begin a new session
- **WHEN** the character resets or reloads after a specialization, atlas, table inspection or silence request
- **THEN** none of those requests remain in the character snapshot
