## ADDED Requirements

### Requirement: Collect final inventory context in one command
The development probe SHALL support a single explicit command to observe related inventory queries in the same frame. The command SHALL use a private table for the freeze check and keep text out of context readings.

#### Scenario: A player has existing measurements
- **WHEN** a player runs the final Forever check
- **THEN** unrelated measurements and longer existing returns remain intact

#### Scenario: A player is in combat
- **WHEN** the player attempts to start the final check during combat
- **THEN** the probe requests a later attempt without starting the check
