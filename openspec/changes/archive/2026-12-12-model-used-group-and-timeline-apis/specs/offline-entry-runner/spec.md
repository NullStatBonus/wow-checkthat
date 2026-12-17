## ADDED Requirements

### Requirement: Stateful timeline and group activities

The level 9 simulator SHALL resolve supported timeline, chat, party and challenge calls from current session state.

#### Scenario: An addon retains a script event timer

- **WHEN** the script pauses an event, advances the virtual clock and resumes it
- **THEN** the retained timer excludes the paused time and advances again after resume

#### Scenario: An event list has a limit

- **WHEN** the addon requests the first visible nonterminal event
- **THEN** filtering precedes sorting by remaining time and applying the count limit
