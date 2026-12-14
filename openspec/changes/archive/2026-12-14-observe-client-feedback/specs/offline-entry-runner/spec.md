## ADDED Requirements
### Requirement: Isolated client feedback
Level 9 SHALL use local state for clipboard text, system messages, keyring occupancy and supported cursor queries.

#### Scenario: Copy an item link
- **WHEN** an addon copies an item link with markup removal enabled
- **THEN** the character snapshot contains the displayed text and the call returns its byte count without writing to the host clipboard

#### Scenario: Notify a system message listener
- **WHEN** an addon sends a system message
- **THEN** its listener receives the text in the client-specific system chat payload
