## ADDED Requirements

### Requirement: In-game source initialization
The level 9 source loader SHALL use the in-game context during both source passes and preserve the captured settings registry.

#### Scenario: An addon loads before login
- **WHEN** startup code queries the generated glue-screen flag
- **THEN** it receives false and the empty in-game addon dialog hook earns no behavior credit

#### Scenario: Source initializes settings
- **WHEN** the harness installs settings definitions and fires the two startup events
- **THEN** the captured registrant slots remain present and a fresh registrar signals readiness once

#### Scenario: Player model pans
- **WHEN** a model uses the player present at UI initialization
- **THEN** Blizzard's camera update uses that character's bounds and a later character change can still use the offline pan calculation
