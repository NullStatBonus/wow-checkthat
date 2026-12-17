## ADDED Requirements

### Requirement: Forever direction notification
Level 9 SHALL deliver an explicit Forever Eclipse direction string once without exposing an Era getter or replacing player state.

#### Scenario: Incoming direction
- **WHEN** a Forever test supplies a direction notice and then clears it
- **THEN** the listener receives the supplied string once and clearing sends nothing
