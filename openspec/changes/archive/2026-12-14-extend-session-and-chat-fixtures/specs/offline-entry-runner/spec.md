## ADDED Requirements
### Requirement: Session and local action state
Level 9 SHALL expose game context before login, distinguish UI reload at file scope, reopen valid seeded NPC dialogs and track local item and vocal playback.

#### Scenario: Reload during an addon test
- **WHEN** an addon reloads its UI
- **THEN** its files see game context and first load is false

#### Scenario: Reopen a closed interaction
- **WHEN** the addon interacts with the seeded valid NPC after closing its frame
- **THEN** the frame show callback observes the reopened state

#### Scenario: Vocal playback disabled
- **WHEN** error speech is disabled and an addon requests a vocal error sound
- **THEN** the harness creates no playback record

### Requirement: Channel and logged message routing
Level 9 SHALL deliver channel membership and notice lines only for active channels and route logged addon messages by prefix.

#### Scenario: Logged message with registered prefix
- **WHEN** a fixture supplies a logged message for a subscribed prefix
- **THEN** the addon receives only the logged variant with nine arguments
