## ADDED Requirements

### Requirement: Keep Forever lobby flags independent
Level 9 SHALL expose supplied Forever party flags for fast login, match search and prematch without changing the game mode.

#### Scenario: Clear fast login
- **WHEN** a test supplies all three flags and an addon clears fast login
- **THEN** fast login is false and the other two flags keep their values

#### Scenario: Omit fast login
- **WHEN** the party snapshot omits fast login and an addon tries to clear it
- **THEN** the fast login query remains unresolved
